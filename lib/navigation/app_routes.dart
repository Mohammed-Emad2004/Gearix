abstract final class AppRoutes {
  static const splash = '/splash';
  static const onboarding = '/';
  static const signIn = '/sign-in';
  static const signUp = '/sign-up';
  static const forgotPassword = '/forgot-password';
  static const verifyCode = '/verify-code';
  static const resetPassword = '/reset-password';
  static const home = '/home';
  static const products = '/products';
  static const favorites = '/favorites';
  static const productDetails = '/product-details';
  static const cart = '/cart';
  static const checkout = '/checkout';
  static const checkoutSuccess = '/checkout/success';
  static const checkoutCancel = '/checkout/cancel';
  static const orderSuccess = '/order-success';
  static const deals = '/deals';
  static const account = '/account';
  static const profile = '/profile';
  static const orders = '/orders';
  static const adminDashboard = '/admin';
  static const adminOrders = '/admin/orders';
  static const orderDetails = '/order-details';
  static const addresses = '/addresses';
  static const settings = '/settings';
  static const about = '/about';
  static const contact = '/contact';

  /// Converts browser URL forms into the internal Navigator route form.
  /// Stripe return URLs may be supplied as either a full URL or the configured
  /// `/#/checkout/...` hash route. Invalid external URLs are left unmatched.
  static String normalizeBrowserRoute(String? value) {
    if (value == null || value.isEmpty) return onboarding;
    final parsed = Uri.tryParse(value);
    if (parsed == null) return value;

    if (parsed.hasScheme || parsed.hasAuthority) {
      if (!const {'http', 'https'}.contains(parsed.scheme) ||
          parsed.host.isEmpty ||
          parsed.userInfo.isNotEmpty) {
        return value;
      }
      if (parsed.hasFragment) {
        final fragment = parsed.fragment;
        final route = fragment.startsWith('/') ? fragment : '/$fragment';
        return route;
      }
      final path = parsed.path.isEmpty ? onboarding : parsed.path;
      return parsed.hasQuery ? '$path?${parsed.query}' : path;
    }

    if (parsed.path == '/' && parsed.hasFragment) {
      final fragment = parsed.fragment;
      return fragment.startsWith('/') ? fragment : '/$fragment';
    }
    return value;
  }
}
