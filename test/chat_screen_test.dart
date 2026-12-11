import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hardware_app/features/chat/chat_screen.dart';
import 'package:hardware_app/features/chat/chat_service.dart';
import 'package:hardware_app/theme/app_theme.dart';

class _PendingChatClient implements ChatClient {
  final List<String> inputs = [];
  final List<Completer<String>> responses = [];
  int resetCount = 0;
  bool disposed = false;

  @override
  Future<String> sendMessage(String text) {
    inputs.add(text);
    final response = Completer<String>();
    responses.add(response);
    return response.future;
  }

  @override
  void resetConversation() => resetCount++;

  @override
  void dispose() => disposed = true;
}

Future<void> _openChat(
  WidgetTester tester,
  _PendingChatClient client, {
  ThemeData? theme,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: theme ?? AppTheme.light,
      home: ChatScreen(chatClient: client),
    ),
  );
}

Future<void> _send(WidgetTester tester, String message) async {
  await tester.enterText(find.byType(TextField), message);
  await tester.tap(find.byTooltip('Send message'));
  await tester.pump();
}

void main() {
  testWidgets('empty chat explains limits and ignores blank submissions', (
    tester,
  ) async {
    final client = _PendingChatClient();
    await _openChat(tester, client);

    expect(
      find.textContaining('Ask a general hardware question'),
      findsOneWidget,
    );
    expect(find.textContaining('not available in this chat'), findsOneWidget);
    await _send(tester, '   ');

    expect(client.inputs, isEmpty);
    expect(find.byType(LinearProgressIndicator), findsNothing);
  });

  testWidgets('pending request guards button and keyboard submissions', (
    tester,
  ) async {
    final client = _PendingChatClient();
    await _openChat(tester, client);
    await _send(tester, '  What is DDR5?  ');

    expect(client.inputs, ['What is DDR5?']);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.readOnly, isTrue);
    expect(
      tester
          .widget<IconButton>(find.widgetWithIcon(IconButton, Icons.send))
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<IconButton>(find.widgetWithIcon(IconButton, Icons.refresh))
          .onPressed,
      isNull,
    );
    // Exercise the handler even if a queued platform keyboard action arrives
    // after the composer became read-only.
    field.controller!.text = 'duplicate';
    field.onSubmitted!('duplicate');
    await tester.pump();
    expect(client.inputs, hasLength(1));

    client.responses.single.complete('DDR5 is a memory generation.');
    await tester.pumpAndSettle();
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(find.text('DDR5 is a memory generation.'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('What is DDR5?')).dy,
      lessThan(tester.getTopLeft(find.text('DDR5 is a memory generation.')).dy),
    );
  });

  testWidgets(
    'unexpected failures are safe and retry preserves one user turn',
    (tester) async {
      final client = _PendingChatClient();
      await _openChat(tester, client);
      await _send(tester, 'Explain memory channels');
      client.responses.single.completeError(
        StateError('sensitive upstream debug text'),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Chat is unavailable. Please try again.'),
        findsOneWidget,
      );
      expect(find.textContaining('sensitive upstream'), findsNothing);
      expect(find.byType(ListView), findsNothing);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Explain memory channels',
      );
      await tester.tap(find.text('Retry'));
      await tester.pump();
      expect(client.inputs, [
        'Explain memory channels',
        'Explain memory channels',
      ]);
      client.responses.last.complete(
        'Memory channels connect the CPU and RAM.',
      );
      await tester.pumpAndSettle();

      expect(find.text('Explain memory channels'), findsOneWidget);
      expect(
        find.text('Memory channels connect the CPU and RAM.'),
        findsOneWidget,
      );
      expect(find.text('Retry'), findsNothing);
      expect(find.text('Chat is unavailable. Please try again.'), findsNothing);
    },
  );

  testWidgets(
    'typed timeout is an error state rather than an assistant reply',
    (tester) async {
      final client = _PendingChatClient();
      await _openChat(tester, client);
      await _send(tester, 'Explain CPU cache');
      const failure = ChatException(ChatErrorCode.timeout);
      client.responses.single.completeError(failure);
      await tester.pumpAndSettle();

      expect(find.text(failure.message), findsOneWidget);
      expect(find.byType(ListView), findsNothing);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(find.text('Retry'), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Explain CPU cache',
      );
    },
  );

  testWidgets('closing a chat while a request is pending does not setState', (
    tester,
  ) async {
    final client = _PendingChatClient();
    await _openChat(tester, client);
    await _send(tester, 'Explain motherboard sockets');

    await tester.pumpWidget(const SizedBox());
    client.responses.single.complete('Sockets determine physical CPU fit.');
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    // An injected client is owned by its caller, not by this widget.
    expect(client.disposed, isFalse);
  });

  testWidgets('new conversation clears transcript and resets model context', (
    tester,
  ) async {
    final client = _PendingChatClient();
    await _openChat(tester, client);
    await _send(tester, 'Explain PCIe');
    client.responses.single.complete('PCIe is an expansion interface.');
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('New conversation'));
    await tester.pumpAndSettle();

    expect(client.resetCount, 1);
    expect(find.text('Explain PCIe'), findsNothing);
    expect(find.text('PCIe is an expansion interface.'), findsNothing);
    expect(
      find.textContaining('Ask a general hardware question'),
      findsOneWidget,
    );
  });

  testWidgets('composer enforces the service input bound', (tester) async {
    final client = _PendingChatClient();
    await _openChat(tester, client);
    await tester.enterText(
      find.byType(TextField),
      'x' * (ChatService.maxInputLength + 5),
    );
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.maxLength, ChatService.maxInputLength);
    expect(field.controller!.text.length, ChatService.maxInputLength);
    expect(client.inputs, isEmpty);
  });

  testWidgets(
    'recent transcript stays bounded and scrolls to the latest reply',
    (tester) async {
      final client = _PendingChatClient();
      await _openChat(tester, client);
      for (var index = 0; index < 22; index++) {
        await _send(tester, 'Question $index');
        client.responses.last.complete(
          'Answer $index: ${'hardware explanation ' * 8}',
        );
        await tester.pumpAndSettle();
      }

      final list = tester.widget<ListView>(find.byType(ListView));
      final delegate = list.childrenDelegate as SliverChildBuilderDelegate;
      expect(delegate.childCount, 40);
      expect(
        list.controller!.offset,
        closeTo(list.controller!.position.maxScrollExtent, 1),
      );
      expect(find.textContaining('Answer 21:'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  for (final entry in {
    'light': AppTheme.light,
    'dark': AppTheme.dark,
  }.entries) {
    testWidgets('composer stays readable and fits at 320px in ${entry.key}', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final client = _PendingChatClient();
      await _openChat(tester, client, theme: entry.value);

      final field = tester.widget<TextField>(find.byType(TextField));
      final colors = entry.value.colorScheme;
      expect(field.style!.color, colors.onSurface);
      expect(field.decoration!.hintStyle!.color, colors.onSurfaceVariant);
      expect(field.decoration!.fillColor, colors.surfaceContainerHighest);
      expect(field.decoration!.labelText, isNull);
      expect(find.text('Ask a hardware question...'), findsOneWidget);
      await _send(tester, 'What is a PSU?');
      client.responses.single.complete('A PSU provides power to components.');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
