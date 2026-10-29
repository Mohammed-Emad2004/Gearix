class AddressItem {
  const AddressItem({
    required this.id,
    required this.label,
    required this.recipientName,
    required this.phone,
    required this.street,
    required this.city,
    required this.governorate,
    this.building = '',
    this.isDefault = false,
  });

  final String id;
  final String label;
  final String recipientName;
  final String phone;
  final String street;
  final String city;
  final String governorate;
  final String building;
  final bool isDefault;

  AddressItem copyWith({bool? isDefault}) => AddressItem(
    id: id,
    label: label,
    recipientName: recipientName,
    phone: phone,
    street: street,
    city: city,
    governorate: governorate,
    building: building,
    isDefault: isDefault ?? this.isDefault,
  );

  Map<String, Object> toJson() => {
    'id': id,
    'label': label,
    'recipientName': recipientName,
    'phone': phone,
    'street': street,
    'city': city,
    'governorate': governorate,
    'building': building,
    'isDefault': isDefault,
  };

  factory AddressItem.fromJson(Map<String, dynamic> json) => AddressItem(
    id: json['id'] as String,
    label: json['label'] as String,
    recipientName: json['recipientName'] as String,
    phone: json['phone'] as String,
    street: json['street'] as String,
    city: json['city'] as String,
    governorate: json['governorate'] as String,
    building: json['building'] as String? ?? '',
    isDefault: json['isDefault'] as bool? ?? false,
  );
}
