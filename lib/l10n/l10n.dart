import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart' show Bidi, NumberFormat;

import 'generated/app_localizations.dart';

extension GearixLocalizations on BuildContext {
  AppLocalizations get l10n =>
      AppLocalizations.of(this) ??
      lookupAppLocalizations(
        Locale(
          Localizations.maybeLocaleOf(this)?.languageCode == 'ar' ? 'ar' : 'en',
        ),
      );
}

/// Display names only: persisted address values and user-entered text stay intact.
String localizedPlaceName(BuildContext context, String name) => switch (name) {
  'Cairo' => context.l10n.geoCairo,
  'New Cairo' => context.l10n.geoNewCairo,
  'Nasr City' => context.l10n.geoNasrCity,
  'Maadi' => context.l10n.geoMaadi,
  'Heliopolis' => context.l10n.geoHeliopolis,
  'Zamalek' => context.l10n.geoZamalek,
  'Downtown' => context.l10n.geoDowntown,
  'Shubra' => context.l10n.geoShubra,
  'Mokattam' => context.l10n.geoMokattam,
  'El Shorouk' => context.l10n.geoElShorouk,
  'Madinaty' => context.l10n.geoMadinaty,
  'Giza' => context.l10n.geoGiza,
  '6th of October' => context.l10n.geo6thOfOctober,
  'Sheikh Zayed' => context.l10n.geoSheikhZayed,
  'Dokki' => context.l10n.geoDokki,
  'Mohandessin' => context.l10n.geoMohandessin,
  'Haram' => context.l10n.geoHaram,
  'Faisal' => context.l10n.geoFaisal,
  'Agouza' => context.l10n.geoAgouza,
  'Alexandria' => context.l10n.geoAlexandria,
  'Smouha' => context.l10n.geoSmouha,
  'Stanley' => context.l10n.geoStanley,
  'Gleem' => context.l10n.geoGleem,
  'Sidi Gaber' => context.l10n.geoSidiGaber,
  'Miami' => context.l10n.geoMiami,
  'Montaza' => context.l10n.geoMontaza,
  'Roushdy' => context.l10n.geoRoushdy,
  'Camp Cesar' => context.l10n.geoCampCesar,
  'Qalyubia' => context.l10n.geoQalyubia,
  'Banha' => context.l10n.geoBanha,
  'Shubra El Kheima' => context.l10n.geoShubraElKheima,
  'Qalyub' => context.l10n.geoQalyub,
  'Khanka' => context.l10n.geoKhanka,
  'Obour City' => context.l10n.geoObourCity,
  'Sharqia' => context.l10n.geoSharqia,
  'Zagazig' => context.l10n.geoZagazig,
  '10th of Ramadan' => context.l10n.geo10thOfRamadan,
  'Belbeis' => context.l10n.geoBelbeis,
  'Faqous' => context.l10n.geoFaqous,
  'Minya El Qamh' => context.l10n.geoMinyaElQamh,
  'Dakahlia' => context.l10n.geoDakahlia,
  'Mansoura' => context.l10n.geoMansoura,
  'Talkha' => context.l10n.geoTalkha,
  'Mit Ghamr' => context.l10n.geoMitGhamr,
  'Sinbillawin' => context.l10n.geoSinbillawin,
  'Dikirnis' => context.l10n.geoDikirnis,
  'Gharbia' => context.l10n.geoGharbia,
  'Tanta' => context.l10n.geoTanta,
  'El Mahalla El Kubra' => context.l10n.geoElMahallaElKubra,
  'Zifta' => context.l10n.geoZifta,
  'Kafr El Zayat' => context.l10n.geoKafrElZayat,
  'Menofia' => context.l10n.geoMenofia,
  'Shibin El Kom' => context.l10n.geoShibinElKom,
  'Menouf' => context.l10n.geoMenouf,
  'Ashmoun' => context.l10n.geoAshmoun,
  'Sadat City' => context.l10n.geoSadatCity,
  'Quesna' => context.l10n.geoQuesna,
  'Beheira' => context.l10n.geoBeheira,
  'Damanhour' => context.l10n.geoDamanhour,
  'Kafr El Dawwar' => context.l10n.geoKafrElDawwar,
  'Edku' => context.l10n.geoEdku,
  'Kom Hamada' => context.l10n.geoKomHamada,
  'Port Said' => context.l10n.geoPortSaid,
  'Port Fouad' => context.l10n.geoPortFouad,
  'Suez' => context.l10n.geoSuez,
  'Arbaeen' => context.l10n.geoArbaeen,
  'Attaka' => context.l10n.geoAttaka,
  'Ismailia' => context.l10n.geoIsmailia,
  'Fayed' => context.l10n.geoFayed,
  'Qantara' => context.l10n.geoQantara,
  'Red Sea' => context.l10n.geoRedSea,
  'Hurghada' => context.l10n.geoHurghada,
  'El Gouna' => context.l10n.geoElGouna,
  'Safaga' => context.l10n.geoSafaga,
  'Marsa Alam' => context.l10n.geoMarsaAlam,
  'Assiut' => context.l10n.geoAssiut,
  'Dairut' => context.l10n.geoDairut,
  'Manfalut' => context.l10n.geoManfalut,
  'Abnoub' => context.l10n.geoAbnoub,
  'Sohag' => context.l10n.geoSohag,
  'Akhmim' => context.l10n.geoAkhmim,
  'Girga' => context.l10n.geoGirga,
  'Tahta' => context.l10n.geoTahta,
  'Luxor' => context.l10n.geoLuxor,
  'Armant' => context.l10n.geoArmant,
  'Esna' => context.l10n.geoEsna,
  'Aswan' => context.l10n.geoAswan,
  'Kom Ombo' => context.l10n.geoKomOmbo,
  'Edfu' => context.l10n.geoEdfu,
  'Egypt' => context.l10n.geoEgypt,
  'Center' => context.l10n.geoCenter,
  _ => name,
};

String localizedNumber(BuildContext context, num value) =>
    NumberFormat.decimalPattern(context.l10n.localeName).format(value);

/// Isolate international identifiers inside bidirectional sentences.
String isolateLtr(String value) => '\u2066$value\u2069';

TextDirection contentDirection(BuildContext context, String text) =>
    text.trim().isEmpty
    ? Directionality.of(context)
    : Bidi.detectRtlDirectionality(text)
    ? TextDirection.rtl
    : TextDirection.ltr;

/// Keep numeric prefixes with customer text while labels retain the UI locale.
class DirectionalInput extends StatelessWidget {
  const DirectionalInput({
    required this.controller,
    required this.builder,
    super.key,
  });

  final TextEditingController controller;
  final Widget Function(TextDirection direction) builder;

  @override
  Widget build(BuildContext context) =>
      ValueListenableBuilder<TextEditingValue>(
        valueListenable: controller,
        builder: (context, value, _) =>
            builder(contentDirection(context, value.text)),
      );
}
