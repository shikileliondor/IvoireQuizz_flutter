import 'dart:async';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../../core/config/api_config.dart';
import '../../account/account_session.dart';
import '../../account/guest_account.dart';

typedef DioFactory = Dio Function({String? authToken});

Dio _defaultDio({String? authToken}) =>
    ApiConfig.createDio(authToken: authToken);

/// `inProgress` : `409 request_in_progress`, le premier envoi de la même
/// demande n'est pas encore terminé côté serveur.
enum GuestStartStatus { created, rateLimited, inProgress, offline, failed }

enum SaveAccountStatus {
  saved,
  accountExists,
  alreadySaved,
  invalid,
  googleUnauthorized,
  googleUnavailable,
  offline,
  failed,
}

class SaveAccountResult {
  const SaveAccountResult(
    this.status, {
    this.welcomeCoins = 0,
    this.fieldErrors = const <String, String>{},
    this.message,
  });

  final SaveAccountStatus status;
  final int welcomeCoins;

  /// Erreurs de validation (`422`) : `email`, `password`, `pseudo`.
  final Map<String, String> fieldErrors;
  final String? message;
}

/// Appels du mode invité : création, sauvegarde (Google ou e-mail) et
/// connexion à un compte existant.
class GuestAuthService {
  GuestAuthService({
    DioFactory? dio,
    FlutterSecureStorage storage = const FlutterSecureStorage(),
  })  : _dio = dio ?? _defaultDio,
        _storage = storage;

  static const String _tokenKey = 'auth_token';

  /// Clé d'idempotence de la création d'invité, gardée jusqu'à un `201`.
  static const String guestRequestKey = 'guest_request_key';

  /// Le serveur peut mettre plus de 10 s à créer l'invité.
  static const Duration guestReceiveTimeout = Duration(seconds: 30);

  final DioFactory _dio;
  final FlutterSecureStorage _storage;

  /// `POST /v1/auth/guest`, sans corps ni jeton, avec l'en-tête
  /// `Idempotency-Key`. Après un échec (délai dépassé, hors ligne, 5xx, 409),
  /// la clé est gardée : le nouvel essai renvoie la même et le serveur rend
  /// le même invité au lieu d'en créer un second (pendant 15 minutes).
  Future<GuestStartStatus> createGuest() async {
    try {
      final String requestKey = await _guestRequestKey();
      final Response<dynamic> response = await _dio().post<dynamic>(
        '/v1/auth/guest',
        options: Options(
          headers: <String, String>{'Idempotency-Key': requestKey},
          receiveTimeout: guestReceiveTimeout,
        ),
      );
      final dynamic data = _data(response.data);
      final dynamic token = data is Map ? data['token'] : null;
      if (response.statusCode != 201 || token is! String || token.isEmpty) {
        return GuestStartStatus.failed;
      }
      // Le jeton est la seule clé du compte invité.
      await _storage.write(key: _tokenKey, value: token);
      await _storage.write(key: 'onboarding_done', value: 'true');
      await _storage.delete(key: 'auth_method');
      await GuestAccount.set(true);
      // Seulement une fois le jeton enregistré.
      await _storage.delete(key: guestRequestKey);
      return GuestStartStatus.created;
    } on DioException catch (error) {
      final int? status = error.response?.statusCode;
      if (status == 429) return GuestStartStatus.rateLimited;
      if (status == 409 &&
          _reason(error.response?.data) == 'request_in_progress') {
        return GuestStartStatus.inProgress;
      }
      if (_isNetworkError(error)) return GuestStartStatus.offline;
      return GuestStartStatus.failed;
    }
  }

  /// Clé gardée d'un essai précédent, sinon une nouvelle, enregistrée avant
  /// l'appel.
  Future<String> _guestRequestKey() async {
    final String? saved = await _storage.read(key: guestRequestKey);
    if (saved != null && saved.isNotEmpty) return saved;
    final String created = _randomKey();
    await _storage.write(key: guestRequestKey, value: created);
    return created;
  }

  static const String _keyAlphabet =
      'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_';

  /// 32 caractères parmi lettres, chiffres, `-` et `_`.
  static String _randomKey() {
    final Random random = Random.secure();
    return String.fromCharCodes(List<int>.generate(
      32,
      (_) => _keyAlphabet.codeUnitAt(random.nextInt(_keyAlphabet.length)),
    ));
  }

  /// `POST /auth/logout` avec le jeton d'un invité abandonné, une fois la
  /// connexion à un autre compte réussie : le serveur supprime cet invité.
  /// Jamais avant la réussite de la connexion. Un échec est sans conséquence.
  static Future<void> closeAbandonedGuest(
    String? guestToken, {
    DioFactory dio = _defaultDio,
  }) async {
    if (guestToken == null || guestToken.isEmpty) return;
    try {
      await dio(authToken: guestToken).post<dynamic>('/auth/logout');
    } catch (error) {
      debugPrint('GUEST LOGOUT ERROR: $error');
    }
  }

  /// `POST /v1/auth/guest/save-google` avec le jeton invité.
  Future<SaveAccountResult> saveWithGoogle(String idToken) => _save(
        '/v1/auth/guest/save-google',
        <String, String>{'id_token': idToken},
        AuthMethod.google,
      );

  /// `POST /v1/auth/guest/save` avec le jeton invité.
  Future<SaveAccountResult> saveWithEmail({
    required String email,
    required String password,
    String? pseudo,
  }) =>
      _save(
        '/v1/auth/guest/save',
        <String, String>{
          'email': email,
          'password': password,
          if (pseudo != null && pseudo.isNotEmpty) 'pseudo': pseudo,
        },
        AuthMethod.password,
      );

  Future<SaveAccountResult> _save(
    String path,
    Map<String, String> body,
    AuthMethod method,
  ) async {
    final String? token = await _storage.read(key: _tokenKey);
    try {
      final Response<dynamic> response =
          await _dio(authToken: token).post<dynamic>(path, data: body);
      final dynamic data = _data(response.data);
      final dynamic user = data is Map ? data['user'] : null;
      final dynamic coins = data is Map ? data['welcome_coins'] : null;
      // Même compte, même jeton : il n'est plus invité.
      await GuestAccount.set(false);
      await GuestAccount.updateFromUser(user);
      await AccountSession.saveAuthMethod(method);
      return SaveAccountResult(
        SaveAccountStatus.saved,
        welcomeCoins: coins is num ? coins.toInt() : 0,
      );
    } on DioException catch (error) {
      final int? status = error.response?.statusCode;
      final dynamic responseBody = error.response?.data;
      final String? message =
          responseBody is Map ? responseBody['message']?.toString() : null;
      if (status == 409) {
        final String? reason = _reason(responseBody);
        if (reason == 'account_exists') {
          return const SaveAccountResult(SaveAccountStatus.accountExists);
        }
        if (reason == 'already_saved') {
          await reloadMe();
          return const SaveAccountResult(SaveAccountStatus.alreadySaved);
        }
      }
      if (status == 422) {
        return SaveAccountResult(
          SaveAccountStatus.invalid,
          fieldErrors: _fieldErrors(responseBody),
          message: message,
        );
      }
      if (method == AuthMethod.google && status == 401) {
        return const SaveAccountResult(SaveAccountStatus.googleUnauthorized);
      }
      if (method == AuthMethod.google && status == 503) {
        return const SaveAccountResult(SaveAccountStatus.googleUnavailable);
      }
      if (_isNetworkError(error)) {
        return const SaveAccountResult(SaveAccountStatus.offline);
      }
      return SaveAccountResult(SaveAccountStatus.failed, message: message);
    }
  }

  /// Compte déjà existant : connexion Google (`POST /v1/auth/google`), puis
  /// le nouveau jeton remplace celui de l'invité. `true` si connecté.
  Future<bool> loginWithGoogle(String idToken) async {
    // Gardé jusqu'à la réussite de la connexion, puis fermé côté serveur.
    final String? guestToken =
        GuestAccount.isGuest.value ? await _storage.read(key: _tokenKey) : null;
    final Response<dynamic> response = await _dio()
        .post<dynamic>('/v1/auth/google', data: {'id_token': idToken});
    final dynamic data = _data(response.data);
    final dynamic token = data is Map ? data['token'] : null;
    if (token is! String || token.isEmpty) return false;
    // La progression invitée n'est pas gardée.
    await AccountSession.clearLocalData();
    await _storage.write(key: _tokenKey, value: token);
    await AccountSession.saveAuthMethod(AuthMethod.google);
    await GuestAccount.set(false);
    await GuestAccount.updateFromUser(data is Map ? data['user'] : null);
    unawaited(closeAbandonedGuest(guestToken, dio: _dio));
    return true;
  }

  /// `GET /v1/me` : met à jour `is_guest` et rend le joueur.
  Future<Map<String, dynamic>?> reloadMe() async {
    try {
      final String? token = await _storage.read(key: _tokenKey);
      final Response<dynamic> response =
          await _dio(authToken: token).get<dynamic>('/v1/me');
      final dynamic data = _data(response.data);
      final dynamic user =
          data is Map && data['user'] is Map ? data['user'] : data;
      if (user is! Map) return null;
      await GuestAccount.updateFromUser(user);
      return Map<String, dynamic>.from(user);
    } catch (_) {
      return null;
    }
  }

  static dynamic _data(dynamic body) => body is Map ? body['data'] : null;

  static String? _reason(dynamic body) {
    if (body is! Map) return null;
    final dynamic errors = body['errors'];
    final dynamic reason = errors is Map ? errors['reason'] : body['reason'];
    return reason?.toString();
  }

  static Map<String, String> _fieldErrors(dynamic body) {
    final dynamic errors = body is Map ? body['errors'] : null;
    if (errors is! Map) return const <String, String>{};
    final Map<String, String> result = <String, String>{};
    for (final String field in const <String>['email', 'password', 'pseudo']) {
      final dynamic value = errors[field];
      final dynamic first =
          value is List && value.isNotEmpty ? value.first : value;
      if (first is String && first.isNotEmpty) result[field] = first;
    }
    return result;
  }

  static bool _isNetworkError(DioException error) =>
      error.response == null &&
      (error.type == DioExceptionType.connectionError ||
          error.type == DioExceptionType.connectionTimeout ||
          error.type == DioExceptionType.sendTimeout ||
          error.type == DioExceptionType.receiveTimeout ||
          error.type == DioExceptionType.unknown);
}
