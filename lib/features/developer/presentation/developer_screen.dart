/// Purpose: Hidden developer/debug screen. Surfaces auth, Google services,
/// Firebase, notifications, app info, health checks, and recent telemetry —
/// metadata only, no user content. Internal tool, not for regular users.
/// Responsibilities: Read the telemetry/health/info services and render them.
/// Dependencies: flutter, flutter_riverpod, telemetry/health/dev-info services.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/datetime/date_formatting.dart';
import '../../../core/health/health_check_service.dart';
import '../../../core/health/health_result.dart';
import '../../../core/metrics/usage_metrics_service.dart';
import '../../../core/notifications/notification_providers.dart';
import '../../../core/telemetry/telemetry_event.dart';
import '../../../core/telemetry/telemetry_service.dart';
import '../../../core/telemetry/token_usage.dart';
import '../../feedback/presentation/feedback_screen.dart';
import '../services/developer_info_service.dart';
import 'widgets/status_row.dart';

Future<void> openDeveloperScreen(BuildContext context) {
  return Navigator.of(context).push(
    MaterialPageRoute(builder: (_) => const DeveloperScreen()),
  );
}

class DeveloperScreen extends ConsumerStatefulWidget {
  const DeveloperScreen({super.key});

  @override
  ConsumerState<DeveloperScreen> createState() => _DeveloperScreenState();
}

class _DeveloperScreenState extends ConsumerState<DeveloperScreen> {
  AppInfo? _app;
  AuthInfo? _auth;
  bool? _notifEnabled;
  int _pending = 0;
  DateTime? _lastNotif;
  List<HealthResult>? _health;
  bool _runningHealth = false;

  MetricWindow _window = MetricWindow.day;
  AppMetrics? _metrics;
  bool _loadingMetrics = false;
  String? _metricsError;

  @override
  void initState() {
    super.initState();
    _load();
    _runHealth();
    _loadMetrics();
  }

  Future<void> _loadMetrics() async {
    setState(() => _loadingMetrics = true);
    AppMetrics? metrics;
    String? error;
    try {
      metrics = await ref
          .read(usageMetricsServiceProvider)
          .load(_window, DateTime.now());
    } catch (e) {
      metrics = null; // Firestore disabled/unreachable — surface why.
      error = e.toString();
    }
    if (!mounted) return;
    setState(() {
      _metrics = metrics;
      _metricsError = error;
      _loadingMetrics = false;
    });
  }

  void _selectWindow(MetricWindow w) {
    if (w == _window) return;
    setState(() => _window = w);
    _loadMetrics();
  }

  Future<void> _load() async {
    final dev = ref.read(developerInfoServiceProvider);
    final notif = ref.read(notificationServiceProvider);
    final app = await dev.appInfo();
    final auth = await dev.authInfo();
    final enabled = await notif.isEnabled();
    final pending = await notif.pendingCount();
    if (!mounted) return;
    setState(() {
      _app = app;
      _auth = auth;
      _notifEnabled = enabled;
      _pending = pending;
      _lastNotif = notif.lastSentAt;
    });
  }

  Future<void> _runHealth() async {
    setState(() => _runningHealth = true);
    final results = await ref.read(healthCheckServiceProvider).runAll();
    if (!mounted) return;
    setState(() {
      _health = results;
      _runningHealth = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final telemetry = ref.read(telemetryServiceProvider);
    final events = telemetry.recent.take(40).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Developer · Debug'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _runningHealth
                ? null
                : () {
                    _load();
                    _runHealth();
                    _loadMetrics();
                  },
          ),
        ],
      ),
      body: ListView(
        children: [
          _betaToolsSection(),
          _appMetricsSection(),
          _appSection(),
          _authSection(),
          _healthSection(),
          _firebaseSection(telemetry),
          _claudeUsageSection(),
          _notificationSection(),
          _telemetrySection(events),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _betaToolsSection() {
    return SectionCard(
      title: 'Beta tools',
      children: [
        const SizedBox(height: 4),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                icon: const Icon(Icons.notifications_active_outlined),
                label: const Text('Test notification'),
                onPressed: _sendTestNotification,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton.icon(
                icon: const Icon(Icons.bug_report_outlined),
                label: const Text('Report a bug'),
                onPressed: () => openFeedback(context),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _sendTestNotification() async {
    await ref
        .read(notificationServiceProvider)
        .show('Sophie', 'Test notification — everything is wired up.');
    ref.read(telemetryServiceProvider).recordOk('notification.test');
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Test notification sent.')),
    );
  }

  Widget _appSection() {
    final a = _app;
    return SectionCard(
      title: 'App information',
      children: a == null
          ? const [Text('…')]
          : [
              StatusRow(label: 'Version', value: a.version),
              StatusRow(label: 'Build', value: a.build),
              StatusRow(label: 'Platform', value: a.platform),
              StatusRow(
                label: 'Environment',
                value: a.environment,
                status: a.environment == 'Production'
                    ? RowStatus.warn
                    : RowStatus.ok,
              ),
            ],
    );
  }

  Widget _authSection() {
    final a = _auth;
    return SectionCard(
      title: 'Authentication',
      children: a == null
          ? const [Text('…')]
          : [
              StatusRow(
                label: 'Firebase login',
                value: a.firebaseSignedIn ? 'Signed in' : 'Signed out',
                status: a.firebaseSignedIn ? RowStatus.ok : RowStatus.bad,
              ),
              StatusRow(label: 'Account', value: a.email ?? '—'),
              StatusRow(
                label: 'Google OAuth',
                value: a.googleConnected ? 'Connected' : 'Disconnected',
                status: a.googleConnected ? RowStatus.ok : RowStatus.bad,
              ),
              StatusRow(
                  label: 'Scopes',
                  value: '${a.grantedScopeCount}/${a.requestedScopeCount}'),
              StatusRow(
                label: 'ID token expires',
                value: a.tokenExpiry == null ? '—' : a.tokenExpiry!.ymdHm,
              ),
            ],
    );
  }

  Widget _healthSection() {
    final h = _health;
    return SectionCard(
      title: 'Google services · health checks',
      children: [
        if (_runningHealth)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: LinearProgressIndicator(minHeight: 2),
          ),
        if (h != null)
          for (final r in h)
            StatusRow(
              label: r.name,
              value: _healthValue(r),
              status: switch (r.status) {
                HealthStatus.ok => RowStatus.ok,
                HealthStatus.fail => RowStatus.bad,
                HealthStatus.skipped => RowStatus.warn,
              },
            ),
        if (h == null && !_runningHealth) const Text('Tap refresh to run.'),
      ],
    );
  }

  String _healthValue(HealthResult r) {
    final base = switch (r.status) {
      HealthStatus.ok => 'OK',
      HealthStatus.fail => 'FAIL',
      HealthStatus.skipped => 'SKIP',
    };
    if (r.detail != null && r.status != HealthStatus.ok) {
      final d = r.detail!;
      return '$base · ${d.length > 40 ? '${d.substring(0, 40)}…' : d}';
    }
    return r.durationMs != null ? '$base · ${r.durationMs}ms' : base;
  }

  Widget _firebaseSection(TelemetryService telemetry) {
    return SectionCard(
      title: 'Firebase',
      children: [
        StatusRow(
          label: 'Auth status',
          value: (_auth?.firebaseSignedIn ?? false) ? 'Active' : 'None',
          status:
              (_auth?.firebaseSignedIn ?? false) ? RowStatus.ok : RowStatus.bad,
        ),
        StatusRow(
          label: 'Firestore',
          value: _loadingMetrics
              ? 'Checking…'
              : (_metrics != null ? 'Connected' : 'Unavailable'),
          status: _loadingMetrics
              ? RowStatus.warn
              : (_metrics != null ? RowStatus.ok : RowStatus.bad),
        ),
        StatusRow(
          label: 'Last successful op',
          value: telemetry.lastSuccessAt == null
              ? '—'
              : telemetry.lastSuccessAt!.ymdHm,
        ),
      ],
    );
  }

  Widget _appMetricsSection() {
    final m = _metrics;
    return SectionCard(
      title: 'App metrics · all users',
      children: [
        const SizedBox(height: 4),
        SegmentedButton<MetricWindow>(
          segments: [
            for (final w in MetricWindow.values)
              ButtonSegment(value: w, label: Text(w.label)),
          ],
          selected: {_window},
          showSelectedIcon: false,
          onSelectionChanged: _loadingMetrics
              ? null
              : (s) => _selectWindow(s.first),
        ),
        const SizedBox(height: 8),
        if (_loadingMetrics)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: LinearProgressIndicator(minHeight: 2),
          ),
        if (m != null) ...[
          StatusRow(label: 'Total registered users', value: '${m.totalUsers}'),
          StatusRow(
              label: 'New users · ${_window.label.toLowerCase()}',
              value: '${m.newUsers}'),
          const Divider(height: 16),
          StatusRow(label: 'Claude requests', value: '${m.requests}'),
          StatusRow(label: 'Input tokens', value: _fmtTokens(m.inputTokens)),
          StatusRow(label: 'Output tokens', value: _fmtTokens(m.outputTokens)),
          StatusRow(label: 'Total tokens', value: _fmtTokens(m.totalTokens)),
          StatusRow(
            label: 'Estimated cost',
            value: '\$${m.costUsd.toStringAsFixed(4)}',
          ),
        ] else if (!_loadingMetrics) ...[
          const StatusRow(
            label: 'Firestore',
            value: 'Unavailable',
            status: RowStatus.bad,
          ),
          if (_metricsError != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                _metricsError!,
                style: TextStyle(
                    fontSize: 11, color: Theme.of(context).colorScheme.error),
              ),
            ),
        ],
      ],
    );
  }

  Widget _claudeUsageSection() {
    final usage = ref.read(tokenUsageProvider);
    final models = usage.byModel;
    return SectionCard(
      title: 'Claude usage (this session)',
      children: [
        StatusRow(label: 'Requests', value: '${usage.requests}'),
        StatusRow(label: 'Input tokens', value: _fmtTokens(usage.inputTokens)),
        StatusRow(label: 'Output tokens', value: _fmtTokens(usage.outputTokens)),
        StatusRow(label: 'Total tokens', value: _fmtTokens(usage.totalTokens)),
        StatusRow(
          label: 'Estimated cost',
          value: '\$${usage.estimatedCostUsd.toStringAsFixed(4)}',
        ),
        if (models.isNotEmpty) const Divider(height: 16),
        for (final m in models)
          StatusRow(
            label: m.model.isEmpty ? '(unknown)' : m.model,
            value: '${m.requests}× · ${_fmtTokens(m.inputTokens + m.outputTokens)} tok '
                '· \$${m.costUsd.toStringAsFixed(4)}',
          ),
      ],
    );
  }

  String _fmtTokens(int n) {
    if (n < 1000) return '$n';
    if (n < 1000000) return '${(n / 1000).toStringAsFixed(1)}K';
    return '${(n / 1000000).toStringAsFixed(2)}M';
  }

  Widget _notificationSection() {
    return SectionCard(
      title: 'Notifications',
      children: [
        StatusRow(
          label: 'Permission',
          value: _notifEnabled == null
              ? 'Unknown'
              : (_notifEnabled! ? 'Granted' : 'Denied'),
          status: _notifEnabled == null
              ? RowStatus.warn
              : (_notifEnabled! ? RowStatus.ok : RowStatus.bad),
        ),
        StatusRow(
            label: 'Last notification',
            value: _lastNotif == null ? '—' : _lastNotif!.ymdHm),
        StatusRow(label: 'Pending scheduled', value: '$_pending'),
      ],
    );
  }

  Widget _telemetrySection(List<TelemetryEvent> events) {
    return SectionCard(
      title: 'Recent telemetry (${events.length})',
      children: events.isEmpty
          ? const [Text('No events yet.')]
          : [
              for (final e in events)
                StatusRow(
                  label: '${e.timestamp.hms}  ${e.operation}',
                  value: e.success ? '${e.durationMs}ms' : (e.errorCode ?? 'FAIL'),
                  status: e.success ? RowStatus.ok : RowStatus.bad,
                ),
            ],
    );
  }

}
