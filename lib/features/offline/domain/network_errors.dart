import 'dart:io';

import 'package:dio/dio.dart';

/// Le serveur n'a pas pu être joint : pas de réseau ou délai dépassé.
bool isNetworkFailure(DioException error) {
  switch (error.type) {
    case DioExceptionType.connectionError:
    case DioExceptionType.connectionTimeout:
    case DioExceptionType.receiveTimeout:
    case DioExceptionType.sendTimeout:
      return true;
    case DioExceptionType.unknown:
      return error.response == null &&
          (error.error is SocketException || error.error is HttpException);
    default:
      return false;
  }
}

/// Une partie hors ligne peut remplacer la partie en ligne : pas de réseau,
/// serveur saturé (`429`) ou en panne (`5xx`). Pour toute autre réponse
/// (étape verrouillée, quiz du jour déjà joué…), le message du serveur
/// s'applique aussi hors ligne.
bool shouldPlayOffline(DioException error) {
  if (isNetworkFailure(error)) return true;
  final int? status = error.response?.statusCode;
  return status == 429 || (status != null && status >= 500);
}
