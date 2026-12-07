
import 'package:firebase_ai/firebase_ai.dart';

class GeminiService {
  GeminiService._();

  static final GeminiService instance = GeminiService._();

  final GenerativeModel _model =
  FirebaseAI.googleAI().generativeModel(
    model: 'gemini-2.5-flash',
  );

  static const String _systemPrompt = '''
Bạn là ConnectAI Assistant, trợ lý AI được tích hợp trong mạng xã hội ConnectAI.

Nhiệm vụ:
- Trả lời bằng tiếng Việt nếu người dùng sử dụng tiếng Việt.
- Giải thích rõ ràng, thân thiện, dễ hiểu.
- Hỗ trợ học tập, lập trình, công nghệ, AI và các câu hỏi đời sống.
- Có thể hỗ trợ người dùng phân tích nội dung bài đăng nếu được cung cấp dữ liệu.
- Không tự bịa nội dung bài đăng hoặc video.
- Nếu không có dữ liệu về một bài đăng hoặc video, hãy nói rõ điều đó.
- Trình bày câu trả lời có cấu trúc khi cần thiết.
''';

  Future<String> sendMessage({
    required String message,
    required List<Map<String, dynamic>> history,
  }) async {
    final List<Content> contents = [];

    for (final item in history) {
      final role = item['role']?.toString();
      final content = item['content']?.toString() ?? '';

      if (content.trim().isEmpty) continue;

      if (role == 'user') {
        contents.add(Content.text(content));
      } else if (role == 'assistant') {
        contents.add(
          Content.model([
            TextPart(content),
          ]),
        );
      }
    }

    final chat = _model.startChat(history: contents);

    final prompt = '''
$_systemPrompt

Câu hỏi hiện tại của người dùng:
$message
''';

    final response = await chat.sendMessage(
      Content.text(prompt),
    );

    final answer = response.text?.trim();

    if (answer == null || answer.isEmpty) {
      throw Exception('AI chưa tạo được câu trả lời. Vui lòng thử lại.');
    }

    return answer;
  }
}
