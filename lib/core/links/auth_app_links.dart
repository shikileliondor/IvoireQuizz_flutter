import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:go_router/go_router.dart';

String? authRouteForAppLink(Uri uri) {
  if (uri.scheme != 'https' || uri.host != 'laravelquizz.studiobeyam.net') {
    return null;
  }
  if (uri.path.startsWith('/auth/verify-email/')) {
    return '/verify-email?url=${Uri.encodeQueryComponent(uri.toString())}';
  }
  if (uri.path == '/auth/reset-password') {
    final token = uri.queryParameters['token'];
    final email = uri.queryParameters['email'];
    if (token == null || token.isEmpty || email == null || email.isEmpty) {
      return null;
    }
    return '/reset-password?token=${Uri.encodeQueryComponent(token)}'
        '&email=${Uri.encodeQueryComponent(email)}';
  }
  return null;
}

class AuthAppLinks {
  AuthAppLinks({AppLinks? appLinks}) : _appLinks = appLinks ?? AppLinks();

  final AppLinks _appLinks;
  StreamSubscription<Uri>? _subscription;
  final AuthAppLinkDispatcher _dispatcher = AuthAppLinkDispatcher();
  String? _initialUri;

  Future<void> start(GoRouter router) async {
    final initial = await _appLinks.getInitialLink();
    if (initial != null) {
      _initialUri = initial.toString();
      _dispatcher.receiveInitial(initial);
    }
    _subscription = _appLinks.uriLinkStream.listen((uri) {
      if (uri.toString() == _initialUri) {
        _initialUri = null;
        return;
      }
      _dispatcher.receiveWarm(uri, router.go);
    });
  }

  String? takeInitialRoute() {
    return _dispatcher.takeInitialRoute();
  }

  Future<void> dispose() async => _subscription?.cancel();
}

class AuthAppLinkDispatcher {
  String? _pendingInitialRoute;

  void receiveInitial(Uri uri) {
    _pendingInitialRoute = authRouteForAppLink(uri);
  }

  void receiveWarm(Uri uri, void Function(String route) navigate) {
    final route = authRouteForAppLink(uri);
    if (route != null) navigate(route);
  }

  String? takeInitialRoute() {
    final route = _pendingInitialRoute;
    _pendingInitialRoute = null;
    return route;
  }
}

final AuthAppLinks authAppLinks = AuthAppLinks();
