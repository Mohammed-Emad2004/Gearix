# Cart interaction implementation

Gearix keeps its existing `AppStore` / `ChangeNotifier` architecture. Cart additions
remain synchronous, stock-clamped operations returning a boolean. This frontend
currently uses the local product catalog and SharedPreferences; there is no cart
API to animate or simulate. The store, API endpoints, authentication, totals,
inventory rules, and persistence format are unchanged.

## Behavior

- Successful additions from catalog, home, deals, favorites, details, and empty-cart
  recommendations create a separate product-artwork overlay. The original stays in
  place. Reusing the existing vector artwork avoids image downloads/decoding.
- A 640 ms eased quadratic path lifts toward the actual visible cart icon, scales
  the artwork to 16%, and fades it during the final 20% of the flight.
- Visible bottom-bar cart targets take priority over header targets on the same
  route. Details uses its pinned header icon. Positions are measured relative to
  the root overlay and rechecked while flying.
- Arrival triggers a 380 ms damped horizontal shake, scale pulse, and accent glow.
  Number changes slide/fade/scale over 220 ms; the first badge has a 280 ms entrance.
  Badge counts read the actual store immediately, independently of flight timing.
- Card and details confirmation lasts 850 ms; empty-cart suggestions use 900 ms.
  Press feedback returns smoothly without blocking another legitimate addition.
- Failed additions show localized stock feedback and reset success indicators.
  Details confirmation reports the actual quantity added when stock clamps a request.
- Missing/hidden targets keep ordinary button/snackbar confirmation. An offscreen
  details gallery uses the visible purchase button as a source. With no usable
  source, only the visible cart impact plays.
- Navigation, target removal, viewport resizing, reduced motion, and scope disposal
  cancel and remove active flights. At most six overlays coexist; cart operations
  are never delayed, skipped, or combined by that visual limit.
- Reduced motion removes flight, shake, hover/press transforms, and animated count
  transitions while retaining truthful feedback. Arabic counts and RTL layout are
  preserved. All overlay artwork is excluded from semantics and ignores input.
- Navigation highlights interpolate without shifting tab spacing; product artwork
  has subtle hover scaling. Existing wishlist, image Hero transitions, skeletons,
  and empty-cart entrance are retained. Measurement keys sit outside Heroes to
  avoid duplicate GlobalKeys in transition shuttles.

## Files

- `lib/widgets/cart_motion.dart`: reusable scope, measured overlay flight, cart
  target, impact, and live-count badge.
- `lib/widgets/cart_add_feedback.dart`: reusable result-driven details button feedback.
- `lib/app.dart`: installs the motion scope above navigation.
- `lib/widgets/catalog/product_card.dart`: measures artwork and animates accepted additions.
- `lib/widgets/catalog/catalog_product_grid.dart`: propagates the actual boolean result.
- `lib/widgets/app_chrome.dart`: bottom target, navigation motion, shared empty-state entrance.
- `lib/screens/catalog/product_details_screen.dart`: gallery/sticky sources, header
  target, actual accepted quantity, and button feedback.
- `lib/screens/catalog/catalog_screen.dart`, `lib/screens/catalog/favorites_screen.dart`,
  `lib/screens/deals/deals_screen.dart`, `lib/screens/home/home_screen.dart`: real
  result propagation and animated header badges. Catalog/deals bottom bars explicitly
  listen to store changes.
- `lib/screens/cart/cart_screens.dart`: empty-cart recommendation flights and disposable feedback timers.

## Verification

`flutter pub get`, `flutter analyze`, `flutter test`, and `flutter build web --no-pub`
were run. Analysis is clean and the full suite passes all 243 tests. Tests cover stock limits, partial additions, total quantity semantics,
removal/clear, persistence hydration, source/destination geometry, curve/shrink and
arrival timing, target priority, rapid additions, rejected additions, scrolling,
navigation/disposal, resizing, reduced motion, RTL, and phone/desktop dimensions.

Dedicated coverage is in `test/cart_store_test.dart`, `test/cart_motion_test.dart`,
and `test/cart_screen_feedback_test.dart`; existing product, navigation,
localization, and responsive regression tests remain part of the full suite.

The release web build succeeds with a Cupertino icon-font warning from Flutter's
font discovery. No dependencies or font configuration were changed for this work.
Browser captures and validation logs are kept outside the repository so generated
build output and screenshots are not shipped as source.

Headless Chrome release-build checks passed at 1440x1000 and 390x844, with
English, Arabic RTL, and reduced motion. Each case persisted a first addition,
stopped repeated taps at the three-item stock limit, showed rejection feedback,
and navigated into the cart without browser errors. Screenshots were inspected
for desktop flight, phone flight, and Arabic layout. Physical-device frame rates
were not measured.
