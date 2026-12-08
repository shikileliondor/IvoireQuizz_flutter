import 'package:google_sign_in/google_sign_in.dart';

const String _configuredGoogleWebClientId = String.fromEnvironment(
  'GOOGLE_WEB_CLIENT_ID',
  defaultValue:
      '121288560456-jj4rih1vl48d655tklm6n30o0g17d5f7.apps.googleusercontent.com',
);

/// ID client Web OAuth, `null` s'il n'est pas configuré.
String? get googleWebClientId => _configuredGoogleWebClientId.trim().isEmpty
    ? null
    : _configuredGoogleWebClientId.trim();

/// Le sélecteur Google n'a pas rendu de jeton d'identité.
class GoogleIdTokenMissing implements Exception {
  const GoogleIdTokenMissing();
}

/// Ouvre le choix du compte Google et rend son `id_token`, ou `null` si le
/// joueur annule. Lève `PlatformException` ou [GoogleIdTokenMissing].
Future<String?> requestGoogleIdToken() async {
  final String? clientId = googleWebClientId;
  if (clientId == null) throw const GoogleIdTokenMissing();
  final GoogleSignIn googleSignIn = GoogleSignIn(
    scopes: const <String>['email', 'profile'],
    serverClientId: clientId,
  );
  // Laisse choisir le compte au lieu de reprendre le précédent.
  await googleSignIn.signOut();
  final GoogleSignInAccount? account = await googleSignIn.signIn();
  if (account == null) return null;
  final String? idToken = (await account.authentication).idToken;
  if (idToken == null || idToken.isEmpty) throw const GoogleIdTokenMissing();
  return idToken;
}
