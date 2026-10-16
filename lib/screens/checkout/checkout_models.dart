enum CheckoutPaymentMethod {
  cashOnDelivery('Cash on Delivery', 'Pay in cash when your order arrives'),
  creditDebitCard(
    'Credit / Debit Card',
    'Visa, MasterCard, or Meeza (Demo Mode)',
  ),
  phoneWallet('Phone Wallet', 'Vodafone Cash, Orange Money, Etisalat, WE'),
  instaPay('InstaPay Egypt', 'Instant national transfer via IPA handle'),
  nbeInstallments(
    'NBE Installments',
    'Up to 24 months via National Bank of Egypt',
  ),
  divideByDays('Divide by Days', 'Split into 3 or 4 flexible payments');

  const CheckoutPaymentMethod(this.title, this.subtitle);
  final String title;
  final String subtitle;
}

enum CheckoutDeliverySpeed {
  standard('Standard Delivery', '2–4 business days', 0.0),
  express('Express Delivery', 'Next business day', 120.0);

  const CheckoutDeliverySpeed(this.title, this.subtitle, this.fee);
  final String title;
  final String subtitle;
  final double fee;
}

const Map<String, List<String>> egyptianGovernoratesAndCities = {
  'Cairo': [
    'New Cairo',
    'Nasr City',
    'Maadi',
    'Heliopolis',
    'Zamalek',
    'Downtown',
    'Shubra',
    'Mokattam',
    'El Shorouk',
    'Madinaty',
  ],
  'Giza': [
    '6th of October',
    'Sheikh Zayed',
    'Dokki',
    'Mohandessin',
    'Haram',
    'Faisal',
    'Agouza',
  ],
  'Alexandria': [
    'Smouha',
    'Stanley',
    'Gleem',
    'Sidi Gaber',
    'Miami',
    'Montaza',
    'Roushdy',
    'Camp Cesar',
  ],
  'Qalyubia': ['Banha', 'Shubra El Kheima', 'Qalyub', 'Khanka', 'Obour City'],
  'Sharqia': [
    'Zagazig',
    '10th of Ramadan',
    'Belbeis',
    'Faqous',
    'Minya El Qamh',
  ],
  'Dakahlia': ['Mansoura', 'Talkha', 'Mit Ghamr', 'Sinbillawin', 'Dikirnis'],
  'Gharbia': ['Tanta', 'El Mahalla El Kubra', 'Zifta', 'Kafr El Zayat'],
  'Menofia': ['Shibin El Kom', 'Menouf', 'Ashmoun', 'Sadat City', 'Quesna'],
  'Beheira': ['Damanhour', 'Kafr El Dawwar', 'Edku', 'Kom Hamada'],
  'Port Said': ['Port Said', 'Port Fouad'],
  'Suez': ['Suez', 'Arbaeen', 'Attaka'],
  'Ismailia': ['Ismailia', 'Fayed', 'Qantara'],
  'Red Sea': ['Hurghada', 'El Gouna', 'Safaga', 'Marsa Alam'],
  'Assiut': ['Assiut', 'Dairut', 'Manfalut', 'Abnoub'],
  'Sohag': ['Sohag', 'Akhmim', 'Girga', 'Tahta'],
  'Luxor': ['Luxor', 'Armant', 'Esna'],
  'Aswan': ['Aswan', 'Kom Ombo', 'Edfu'],
};
