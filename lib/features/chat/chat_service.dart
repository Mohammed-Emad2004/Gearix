import 'package:google_generative_ai/google_generative_ai.dart';

class ChatService {
  static const String apiKey =
      'AQ.Ab8RN6I3q4GVj4sv0UhxdAJd7T0TSCpFZkKwVOU1BHy4ETVh-Q';

  late final GenerativeModel _model;

  ChatService() {
    _model = GenerativeModel(model: 'gemini-pro', apiKey: apiKey);
  }

  Future<String> sendMessage(String userMessage) async {
    try {
      final content = [Content.text(userMessage)];
      final response = await _model.generateContent(content);
      return response.text ?? 'Sorry , I couldn\'t process the response.';
    } catch (e) {
      return 'An error occurred while connecting to the service: ${e.toString()}';
    }
  }
}
