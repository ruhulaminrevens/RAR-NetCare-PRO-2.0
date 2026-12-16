import 'package:material_ui/material_ui.dart';

/// NetCare PRO design tokens.
///
/// One source for colour, spacing, shape and motion so every screen reads as
/// one product. Each top-level section owns an accent from [NcPalette] so the
/// user can tell at a glance where they are.
abstract final class NcPalette {
  // Brand.
  static const teal = Color(0xFF31D6C4);
  static const azure = Color(0xFF35A7FF);
  static const violet = Color(0xFF8B6CFF);
  static const magenta = Color(0xFFF15BB5);
  static const amber = Color(0xFFFFB547);
  static const coral = Color(0xFFFF6B6B);
  static const lime = Color(0xFF7BE38F);

  // Surfaces.
  static const night = Color(0xFF050B17);
  static const nightSurface = Color(0xFF0B1626);
  static const nightRaised = Color(0xFF112138);
  static const nightLine = Color(0xFF1E3350);
  static const day = Color(0xFFF2F6FB);
  static const daySurface = Color(0xFFFFFFFF);
  static const dayLine = Color(0xFFDDE6F0);

  // Status.
  static const good = Color(0xFF2BD47D);
  static const fair = Color(0xFFFFB547);
  static const poor = Color(0xFFFF5C6C);
  static const idle = Color(0xFF8A9BB4);
}

/// Accent colours, one per top-level section.
enum NcAccent {
  home(NcPalette.teal, NcPalette.azure),
  wifi(NcPalette.azure, NcPalette.violet),
  nearby(NcPalette.violet, NcPalette.magenta),
  tracker(NcPalette.amber, NcPalette.coral),
  isp(NcPalette.magenta, NcPalette.violet),
  records(NcPalette.azure, NcPalette.teal),
  safety(NcPalette.good, NcPalette.teal);

  const NcAccent(this.color, this.partner);

  final Color color;
  final Color partner;

  LinearGradient get gradient => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [color, partner],
  );
}

abstract final class NcGradients {
  static const aurora = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [NcPalette.teal, NcPalette.azure, NcPalette.violet],
  );

  static const sunrise = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [NcPalette.amber, NcPalette.coral, NcPalette.magenta],
  );

  static const signal = LinearGradient(
    colors: [NcPalette.poor, NcPalette.fair, NcPalette.good],
  );
}

abstract final class NcSpace {
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 20.0;
  static const xxl = 28.0;

  /// Inside every card.
  static const card = lg;

  /// Between cards in a column or grid.
  static const gap = md;

  /// Widest a page's content grows on large windows.
  static const maxWidth = 1180.0;

  /// Horizontal page padding that grows on wide windows.
  static double page(double width) => width >= 1100
      ? 32
      : width >= 700
      ? 24
      : 16;
}

/// Font sizes, one per text role. The theme maps them onto Material's text
/// styles, so widgets pick a role from the theme, never a raw size.
abstract final class NcType {
  /// The one big reading on a page.
  static const hero = 34.0;

  /// A page title.
  static const page = 24.0;

  /// A metric's value.
  static const value = 20.0;

  /// A card title.
  static const card = 16.0;

  /// A row or item title, and button text.
  static const item = 14.0;

  /// Body copy.
  static const body = 14.0;

  /// Captions and field labels.
  static const caption = 12.5;

  /// Section labels and tags.
  static const tag = 11.0;
}

/// Corner radii: cards, the tiles and inputs inside them, and pills.
/// One size for every button, so filled, outlined and text buttons line up.
abstract final class NcButton {
  /// Every button is at least this tall; the width follows the label.
  static const size = Size(64, 44);
  static const padding = EdgeInsets.symmetric(horizontal: 18, vertical: 10);

  /// The widest a button may grow, so none stretches across a big screen.
  static const maxWidth = 360.0;
}

abstract final class NcRadius {
  static const sm = Radius.circular(12);
  static const md = Radius.circular(16);
  static const lg = Radius.circular(20);
  static const pill = Radius.circular(999);
}

abstract final class NcMotion {
  static const quick = Duration(milliseconds: 160);
  static const medium = Duration(milliseconds: 280);
  static const slow = Duration(milliseconds: 520);
  static const curve = Curves.easeOutCubic;
}

/// How good a reading is, mapped to a status colour.
enum NcTone {
  good(NcPalette.good),
  fair(NcPalette.fair),
  poor(NcPalette.poor),
  neutral(NcPalette.idle);

  const NcTone(this.color);

  final Color color;

  /// Latency: lower is better.
  static NcTone latency(double? ms, {double good = 60, double fair = 150}) {
    if (ms == null) return neutral;
    if (ms <= good) return NcTone.good;
    if (ms <= fair) return NcTone.fair;
    return poor;
  }

  /// Wi-Fi RSSI in dBm: higher is better.
  static NcTone wifiRssi(num? dbm) {
    if (dbm == null) return neutral;
    if (dbm >= -60) return NcTone.good;
    if (dbm >= -72) return NcTone.fair;
    return poor;
  }

  /// LTE/NR RSRP in dBm: higher is better.
  static NcTone rsrp(num? dbm) {
    if (dbm == null) return neutral;
    if (dbm >= -95) return NcTone.good;
    if (dbm >= -110) return NcTone.fair;
    return poor;
  }

  /// Throughput in Mbps: higher is better.
  static NcTone throughput(double? mbps) {
    if (mbps == null) return neutral;
    if (mbps >= 25) return NcTone.good;
    if (mbps >= 8) return NcTone.fair;
    return poor;
  }
}

extension NcContext on BuildContext {
  bool get ncDark => Theme.of(this).brightness == Brightness.dark;

  Color get ncSurface => ncDark ? NcPalette.nightSurface : NcPalette.daySurface;

  Color get ncLine => ncDark ? NcPalette.nightLine : NcPalette.dayLine;

  /// A raised surface inside a card, for tiles and inputs.
  Color get ncRaised => ncDark
      ? NcPalette.nightRaised.withValues(alpha: .55)
      : const Color(0xFFF4F7FB);

  Color get ncMuted => Theme.of(this).colorScheme.onSurfaceVariant;
}
