import '../../../core/config/api_config.dart';

List<dynamic> extractQuestionPayload(dynamic payload) {
  if (payload is List) return payload;
  if (payload is! Map) return const <dynamic>[];

  final dynamic data = payload['data'];
  if (data is List) return data;
  if (data is! Map) return const <dynamic>[];

  final dynamic questions = data['questions'];
  if (questions is List) return questions;

  final dynamic nestedData = data['data'];
  if (nestedData is List) return nestedData;
  return const <dynamic>[];
}

/// Niveau de difficulté : 1 (facile), 2 (moyen), 3 (difficile), ou `null`
/// si la valeur est inconnue. L'API envoie du texte (`"medium"`), d'anciennes
/// réponses un nombre.
int? parseDifficulty(dynamic value) {
  if (value is num) return value.toInt();
  final String text = value?.toString().trim().toLowerCase() ?? '';
  switch (text) {
    case 'easy':
    case 'facile':
      return 1;
    case 'medium':
    case 'moyen':
      return 2;
    case 'hard':
    case 'difficile':
      return 3;
  }
  return int.tryParse(text);
}

/// URL de l'image d'une question (un logo par exemple), ou `null` si elle
/// n'en a pas ou si l'URL n'est pas une adresse web.
String? questionImageUrl(Map<String, dynamic> question) {
  final dynamic rawUrl = question['image_url'] ?? question['image'];
  final String url = rawUrl?.toString().trim() ?? '';
  final Uri? uri = Uri.tryParse(url);
  if (uri == null || url.isEmpty) {
    return null;
  }
  if (uri.isScheme('http') || uri.isScheme('https')) return url;

  // Le backend stocke `image` comme chemin Laravel (`storage/...`).
  if (question['image'] != null && !uri.hasScheme) {
    return Uri.parse('${ApiConfig.baseUrl}/').resolve(url).toString();
  }
  return null;
}

/// Fichier de l'image gardé sur le téléphone (campagne hors ligne).
String? questionLocalImagePath(Map<String, dynamic> question) {
  final String path = question['local_image_path']?.toString().trim() ?? '';
  return path.isEmpty ? null : path;
}

/// Une question déclarée comme image conserve sa zone visuelle même lorsque
/// l'API n'a pas fourni d'URL exploitable, afin d'afficher un fallback clair.
bool isImageQuestion(Map<String, dynamic> question) =>
    question['type']?.toString().trim().toLowerCase() == 'image' ||
    questionImageUrl(question) != null ||
    questionLocalImagePath(question) != null;

Map<String, dynamic> quizQuestionQuery({
  required String mode,
  int? categoryId,
}) =>
    <String, dynamic>{
      'mode': mode,
      if (categoryId != null) 'category_id': categoryId.toString(),
    };
