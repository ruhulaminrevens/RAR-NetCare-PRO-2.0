import 'package:material_ui/material_ui.dart';

import '../core/app_strings.dart';
import '../design/nc_tokens.dart';
import '../models/network_profile.dart';
import '../services/network_check_service.dart';
import '../services/storage_service.dart';
import 'diagnostics_page.dart';
import 'monitor_page.dart';
import 'route_diagnostics_page.dart';
import 'section_scaffold.dart';

/// The Tracker tab: live checks, the route to a host, CDN response times and
/// the user's own network profile.
class TrackerPage extends StatefulWidget {
  const TrackerPage({
    required this.strings,
    required this.active,
    required this.section,
    required this.snapshot,
    required this.loadingNetwork,
    required this.profile,
    required this.storage,
    required this.onSaveProfile,
    this.checkService,
    super.key,
  });

  final AppStrings strings;

  /// Whether the Tracker tab is the one on screen.
  final bool active;

  /// Which part is showing: 0 live check, 1 route, 2 CDN, 3 my network. The
  /// shell sets it to open a part from elsewhere.
  final ValueNotifier<int> section;
  final NetworkSnapshot? snapshot;
  final bool loadingNetwork;
  final NetworkProfile profile;
  final StorageService storage;
  final Future<void> Function(NetworkProfile profile) onSaveProfile;
  final NetworkCheckService? checkService;

  @override
  State<TrackerPage> createState() => _TrackerPageState();
}

class _TrackerPageState extends State<TrackerPage> {
  final _visited = <int>{};

  @override
  Widget build(BuildContext context) {
    final strings = widget.strings;
    return ValueListenableBuilder<int>(
      valueListenable: widget.section,
      builder: (context, section, _) {
        _visited.add(section);
        Widget lazy(int index, Widget Function() build) =>
            _visited.contains(index) ? build() : const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionHeaderBar(
              title: strings.t('navTracker'),
              subtitle: strings.t('trackerSubtitle'),
              icon: Icons.alt_route_rounded,
              accent: NcAccent.tracker,
            ),
            SectionPills(
              accent: NcAccent.tracker,
              selected: section,
              onSelected: (value) => widget.section.value = value,
              labels: [
                strings.t('monitor'),
                strings.t('routeTrace'),
                'CDN',
                strings.t('myNetwork'),
              ],
            ),
            Expanded(
              child: IndexedStack(
                index: section,
                children: [
                  lazy(
                    0,
                    () => MonitorPage(
                      strings: strings,
                      active: widget.active && section == 0,
                      snapshot: widget.snapshot,
                      storage: widget.storage,
                      service: widget.checkService,
                      showHeading: false,
                    ),
                  ),
                  lazy(
                    1,
                    () => RouteDiagnosticsPage(
                      strings: strings,
                      section: RouteSection.trace,
                      homeAsn: widget.snapshot?.publicInfo?.asn,
                      homeCountry: widget.snapshot?.publicInfo?.countryCode,
                    ),
                  ),
                  lazy(
                    2,
                    () => RouteDiagnosticsPage(
                      strings: strings,
                      section: RouteSection.cdn,
                      homeAsn: widget.snapshot?.publicInfo?.asn,
                      homeCountry: widget.snapshot?.publicInfo?.countryCode,
                    ),
                  ),
                  lazy(
                    3,
                    () => DiagnosticsPage(
                      strings: strings,
                      profile: widget.profile,
                      snapshot: widget.snapshot,
                      loading: widget.loadingNetwork,
                      onSaveAndRun: widget.onSaveProfile,
                      showHeading: false,
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
