import '../logic/tidy_up.dart';

/// What a left-to-right swipe does on an open item. On ticked-off items the
/// swipe always undoes the check.
enum SwipeAction {
  snooze('Snooze until tomorrow', 'Hides the item until tomorrow morning. Costs bamboo.'),
  postpone('Postpone deadline by a day', 'Free while the deadline is far; costs bamboo when it is close.'),
  pin('Pin to top', 'Moves the item to the top of the list.'),
  category('Move to category', 'Pick a cloud for the item.'),
  deadline('Set deadline', 'Opens the days-from-now dial.'),
  remindLater('Remind me later today', 'A one-off nudge in three hours.'),
  duplicate('Duplicate', 'Copies the item, handy for recurring chores.'),
  basket('Put in leave basket', 'Reminds you when you leave this place or your Wi-Fi.'),
  share('Share', 'Shares the item as text.');

  const SwipeAction(this.label, this.description);
  final String label;
  final String description;
}

/// How hard the sad pandas nag (notifications and widgets).
enum NagIntensity {
  off('Off'),
  gentle('Gentle'),
  normal('Normal'),
  persistent('Persistent');

  const NagIntensity(this.label);
  final String label;
}

/// User preferences, stored in settings.json in the App Group container.
class AppSettings {
  const AppSettings({
    this.swipeAction = SwipeAction.snooze,
    this.nagIntensity = NagIntensity.normal,
    this.quietStartHour = 22,
    this.quietEndHour = 8,
    this.leaveRadiusMeters = 50,
    this.leaveOnPlace = true,
    this.leaveOnWifi = true,
    this.icloudSync = true,
    this.tidyIntro,
    this.tidySince,
  });

  final SwipeAction swipeAction;
  final NagIntensity nagIntensity;
  final int quietStartHour;
  final int quietEndHour;

  /// Leave basket: remind when more than this far from where it was armed.
  final int leaveRadiusMeters;
  final bool leaveOnPlace;

  /// Leave basket: remind when the Wi-Fi connection drops.
  final bool leaveOnWifi;

  /// Sync notes, categories and bamboo through iCloud (this setting itself
  /// stays on the device).
  final bool icloudSync;

  /// Morning tidy-up, first run on this device: null until Red Panda decided
  /// whether this device was in use before the tidy-up existed. The on/off
  /// choice itself is synced (shared_settings.json, see logic/tidy_up.dart).
  final TidyIntro? tidyIntro;

  /// When this device first saw the tidy-up.
  final DateTime? tidySince;

  static const leaveRadiusChoices = [50, 100, 150, 200, 300, 500, 1000];

  AppSettings copyWith({
    SwipeAction? swipeAction,
    NagIntensity? nagIntensity,
    int? quietStartHour,
    int? quietEndHour,
    int? leaveRadiusMeters,
    bool? leaveOnPlace,
    bool? leaveOnWifi,
    bool? icloudSync,
    TidyIntro? tidyIntro,
    DateTime? tidySince,
  }) =>
      AppSettings(
        swipeAction: swipeAction ?? this.swipeAction,
        nagIntensity: nagIntensity ?? this.nagIntensity,
        quietStartHour: quietStartHour ?? this.quietStartHour,
        quietEndHour: quietEndHour ?? this.quietEndHour,
        leaveRadiusMeters: leaveRadiusMeters ?? this.leaveRadiusMeters,
        leaveOnPlace: leaveOnPlace ?? this.leaveOnPlace,
        leaveOnWifi: leaveOnWifi ?? this.leaveOnWifi,
        icloudSync: icloudSync ?? this.icloudSync,
        tidyIntro: tidyIntro ?? this.tidyIntro,
        tidySince: tidySince ?? this.tidySince,
      );

  static T _enum<T extends Enum>(List<T> values, Object? name, T fallback) =>
      values.where((v) => v.name == name).firstOrNull ?? fallback;

  factory AppSettings.fromJson(Map<String, dynamic> j) => AppSettings(
        swipeAction: _enum(SwipeAction.values, j['swipeAction'], SwipeAction.snooze),
        nagIntensity: _enum(NagIntensity.values, j['nagIntensity'], NagIntensity.normal),
        quietStartHour: (j['quietStartHour'] as int?) ?? 22,
        quietEndHour: (j['quietEndHour'] as int?) ?? 8,
        leaveRadiusMeters: (j['leaveRadiusMeters'] as int?) ?? 50,
        leaveOnPlace: (j['leaveOnPlace'] as bool?) ?? true,
        leaveOnWifi: (j['leaveOnWifi'] as bool?) ?? true,
        icloudSync: (j['icloudSync'] as bool?) ?? true,
        tidyIntro: TidyIntro.values.where((v) => v.name == j['tidyIntro']).firstOrNull,
        tidySince: DateTime.tryParse((j['tidySince'] as String?) ?? ''),
      );

  Map<String, dynamic> toJson() => {
        'swipeAction': swipeAction.name,
        'nagIntensity': nagIntensity.name,
        'quietStartHour': quietStartHour,
        'quietEndHour': quietEndHour,
        'leaveRadiusMeters': leaveRadiusMeters,
        'leaveOnPlace': leaveOnPlace,
        'leaveOnWifi': leaveOnWifi,
        'icloudSync': icloudSync,
        if (tidyIntro != null) 'tidyIntro': tidyIntro!.name,
        if (tidySince != null) 'tidySince': tidySince!.toUtc().toIso8601String(),
      };
}
