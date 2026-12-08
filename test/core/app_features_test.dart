import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ivoire_quiz/core/config/app_features.dart';
import 'package:ivoire_quiz/core/router/app_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Dio de test : `/v1/app-config` rend [body], ou une erreur réseau.
Dio configApi(Object? body, {int status = 200}) {
  final Dio dio = Dio(BaseOptions(baseUrl: 'https://test/api'));
  dio.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
    if (body == null) {
      handler.reject(DioException(
        requestOptions: options,
        type: DioExceptionType.connectionError,
      ));
      return;
    }
    final response = Response<dynamic>(
      requestOptions: options,
      statusCode: status,
      data: body,
    );
    if (status >= 400) {
      handler.reject(DioException(
        requestOptions: options,
        response: response,
        type: DioExceptionType.badResponse,
      ));
    } else {
      handler.resolve(response);
    }
  }));
  return dio;
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await AppFeatures.load();
  });

  test('la Campagne est visible par défaut', () {
    expect(AppFeatures.campaignEnabled.value, isTrue);
    expect(campaignRedirect('/campaign'), isNull);
  });

  test('l’admin masque la Campagne : carte inaccessible, valeur gardée',
      () async {
    await AppFeatures.refresh(
      dio: configApi(<String, dynamic>{
        'success': true,
        'data': <String, dynamic>{'campaign_enabled': false},
      }),
    );
    expect(AppFeatures.campaignEnabled.value, isFalse);
    expect(campaignRedirect('/campaign'), '/home');
    // Une partie déjà commencée peut se terminer.
    expect(campaignRedirect('/campaign/quiz'), isNull);

    // Hors ligne au prochain lancement : la dernière valeur reste.
    await AppFeatures.load();
    await AppFeatures.refresh(dio: configApi(null));
    expect(AppFeatures.campaignEnabled.value, isFalse);
  });

  test('ancienne API (404) ou réponse sans le champ : rien ne change',
      () async {
    await AppFeatures.refresh(
      dio: configApi(<String, dynamic>{'message': 'Not found'}, status: 404),
    );
    expect(AppFeatures.campaignEnabled.value, isTrue);

    await AppFeatures.refresh(
      dio: configApi(<String, dynamic>{'success': true, 'data': {}}),
    );
    expect(AppFeatures.campaignEnabled.value, isTrue);
  });
}
