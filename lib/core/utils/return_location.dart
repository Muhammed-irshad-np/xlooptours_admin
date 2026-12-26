/// Where to go after login: the `from` location the user was redirected
/// away from, if it is an in-app path, otherwise the dashboard.
String safeReturnLocation(String? from) {
  if (from == null ||
      !from.startsWith('/') ||
      from.startsWith('//') ||
      from.startsWith('/login') ||
      from == '/') {
    return '/home';
  }
  return from;
}

/// The login page for someone who is not signed in. It remembers [current]
/// so login can return there, but not after a logout: whoever signs in next
/// starts on the dashboard, not in the previous user's module.
String loginLocation(Uri current, {required bool loggedOut}) {
  if (loggedOut || current.path == '/') return '/login';
  return Uri(
    path: '/login',
    queryParameters: {'from': current.toString()},
  ).toString();
}
