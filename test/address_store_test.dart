import 'package:flutter_test/flutter_test.dart';
import 'package:hardware_app/models/address.dart';
import 'package:hardware_app/state/app_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  const address = AddressItem(
    id: 'new-address',
    label: 'Studio',
    recipientName: 'Test Customer',
    phone: '+20 100 123 4567',
    street: '25 Test Street',
    building: '4B',
    city: 'Maadi',
    governorate: 'Cairo',
  );

  test(
    'saved addresses and selected default survive a store restart',
    () async {
      final store = AppStore();
      await store.hydrated;
      store.saveAddress(address);
      store.setDefaultAddress(address.id);
      await Future<void>.delayed(Duration.zero);

      final restarted = AppStore();
      await restarted.hydrated;
      expect(restarted.addresses.length, 3);
      expect(restarted.defaultAddress?.id, address.id);
      expect(restarted.defaultAddress?.building, '4B');
      expect(restarted.defaultAddress?.governorate, 'Cairo');
      expect(restarted.addresses.where((item) => item.isDefault), hasLength(1));
      store.dispose();
      restarted.dispose();
    },
  );

  test('deleting and undoing the default preserves selection and order', () {
    final store = AppStore(enablePersistence: false);
    final original = store.defaultAddress!;
    store.removeAddress(original.id);
    expect(store.defaultAddress?.id, 'addr-2');
    store.restoreAddress(original, 0, defaultAddressId: original.id);
    expect(store.addresses.first.id, original.id);
    expect(store.defaultAddress?.id, original.id);
    expect(store.addresses.where((item) => item.isDefault), hasLength(1));
    store.dispose();
  });

  test(
    'an empty address book survives restart and first save is default',
    () async {
      final store = AppStore();
      await store.hydrated;
      for (final saved in store.addresses.toList()) {
        store.removeAddress(saved.id);
      }
      await Future<void>.delayed(Duration.zero);
      final restarted = AppStore();
      await restarted.hydrated;
      expect(restarted.addresses, isEmpty);
      expect(restarted.defaultAddress, isNull);
      restarted.saveAddress(address);
      expect(restarted.defaultAddress?.id, address.id);
      await Future<void>.delayed(Duration.zero);
      store.dispose();
      restarted.dispose();
    },
  );

  test(
    'malformed addresses do not block other persisted preferences',
    () async {
      SharedPreferences.setMockInitialValues({
        'gearix_addresses_v1': '[{"id":"incomplete"}]',
        'gearix_onboarding_completed_v1': true,
        'gearix_favorites_v1': ['laptop-rog-strix-g16'],
      });
      final store = AppStore();
      await store.hydrated;
      expect(store.isHydrated, isTrue);
      expect(store.onboardingCompleted, isTrue);
      expect(store.addresses.length, 2);
      store.dispose();
    },
  );
}
