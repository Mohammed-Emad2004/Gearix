import 'package:material_ui/material_ui.dart';

import 'chat_message.dart';
import 'chat_service.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, this.chatClient});

  final ChatClient? chatClient;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final List<ChatMessage> _messages = [];
  late final ChatClient _chatClient;
  late final bool _ownsChatClient;
  static const int _maxVisibleMessages = 40;
  bool _isLoading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _ownsChatClient = widget.chatClient == null;
    _chatClient = widget.chatClient ?? ChatService();
  }

  @override
  void dispose() {
    _controller.dispose();
    _scrollController.dispose();
    if (_ownsChatClient) _chatClient.dispose();
    super.dispose();
  }

  Future<void> _handleSubmittedText() async {
    if (_isLoading) return;
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    if (text.length > ChatService.maxInputLength) {
      setState(() {
        _error = const ChatException(ChatErrorCode.invalidInput).message;
      });
      return;
    }

    setState(() {
      _controller.clear();
      _error = null;
      _messages.add(ChatMessage(text: text, isUser: true));
      _isLoading = true;
    });
    _scrollToLatest();

    try {
      final response = await _chatClient.sendMessage(text);
      if (!mounted) return;
      setState(() {
        _messages.add(ChatMessage(text: response, isUser: false));
        if (_messages.length > _maxVisibleMessages) {
          _messages.removeRange(0, _messages.length - _maxVisibleMessages);
        }
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        // The service commits only successful turns. Restore the failed input
        // rather than displaying an error as an assistant reply or duplicating
        // the user turn when Retry is pressed.
        _messages.removeLast();
        _controller.text = text;
        _error = error is ChatException
            ? error.message
            : 'Chat is unavailable. Please try again.';
      });
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
        _scrollToLatest();
      }
    }
  }

  void _resetConversation() {
    if (_isLoading) return;
    _chatClient.resetConversation();
    setState(() {
      _messages.clear();
      _controller.clear();
      _error = null;
    });
  }

  void _scrollToLatest() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Gearix AI Assistant'),
        backgroundColor: Colors.deepPurple,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'New conversation',
            onPressed: _isLoading ? null : _resetConversation,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: _messages.isEmpty
                ? const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'Ask a general hardware question.\n\n'
                        'Live Gearix prices, stock, recommendations, and '
                        'confirmed product compatibility are not available '
                        'in this chat.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  )
                : ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.all(16.0),
                    itemCount: _messages.length,
                    itemBuilder: (context, index) {
                      final message = _messages[index];
                      return Align(
                        alignment: message.isUser
                            ? Alignment.centerRight
                            : Alignment.centerLeft,
                        child: Container(
                          margin: const EdgeInsets.symmetric(vertical: 6.0),
                          padding: const EdgeInsets.all(12.0),
                          constraints: BoxConstraints(
                            maxWidth: MediaQuery.of(context).size.width * 0.75,
                          ),
                          decoration: BoxDecoration(
                            color: message.isUser
                                ? colors.primaryContainer
                                : colors.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(12.0),
                          ),
                          child: Text(
                            message.text,
                            style: TextStyle(
                              color: message.isUser
                                  ? colors.onPrimaryContainer
                                  : colors.onSurface,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),

          if (_isLoading)
            const Padding(
              padding: EdgeInsets.all(8.0),
              child: LinearProgressIndicator(
                color: Colors.deepPurple,
                semanticsLabel: 'Waiting for assistant',
              ),
            ),

          if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(
                    child: Semantics(
                      liveRegion: true,
                      child: Text(
                        _error!,
                        style: TextStyle(color: colors.error),
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _isLoading ? null : _handleSubmittedText,
                    child: const Text('Retry'),
                  ),
                ],
              ),
            ),

          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 12.0,
                vertical: 8.0,
              ),
              color: colors.surface,
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      readOnly: _isLoading,
                      textInputAction: TextInputAction.send,
                      maxLength: ChatService.maxInputLength,
                      minLines: 1,
                      maxLines: 4,
                      style: TextStyle(color: colors.onSurface),
                      decoration: InputDecoration(
                        hintText: 'Ask a hardware question...',
                        hintStyle: TextStyle(color: colors.onSurfaceVariant),
                        hintFadeDuration: Duration.zero,
                        floatingLabelBehavior: FloatingLabelBehavior.never,
                        filled: true,
                        fillColor: colors.surfaceContainerHighest,
                        border: const OutlineInputBorder(),
                      ),
                      onSubmitted: (_) => _handleSubmittedText(),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Send message',
                    icon: const Icon(Icons.send, color: Colors.deepPurple),
                    onPressed: _isLoading ? null : _handleSubmittedText,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
