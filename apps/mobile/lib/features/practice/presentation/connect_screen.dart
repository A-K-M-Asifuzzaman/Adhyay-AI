import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/palette.dart';
import '../../../app/theme/theme.dart';
import '../../../core/api/api_client.dart';
import '../../../core/connect/connect_repository.dart';
import '../../../design/aurora/aurora_backdrop.dart';
import '../../../design/aurora/aurora_glass.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/widgets/adhyay_card.dart';
import '../../../shared/widgets/states.dart';
import 'practice_screen.dart';

/// Adhyay Connect: practise by SMS or USSD on any phone, without internet. Everything shown is
/// the server's real state; the service is "working" only after the network has accepted a
/// message, and codes appear only once AppLink has assigned them.
class ConnectScreen extends ConsumerStatefulWidget {
  const ConnectScreen({super.key});

  @override
  ConsumerState<ConnectScreen> createState() => _ConnectScreenState();
}

class _ConnectScreenState extends ConsumerState<ConnectScreen> {
  ({String code, String smsText, String? shortCode})? _code;
  Object? _error;
  bool _busy = false;

  Future<void> _run(Future<void> Function(ConnectRepository repo) work) async {
    final repo = ref.read(connectRepositoryProvider);
    if (repo == null || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await work(repo);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return _ConnectPage(
      title: l10n.connectTitle,
      children: [
        _ConnectIntro(
          title: l10n.connectTitle,
          description: l10n.connectIntro,
          icon: Icons.sms_outlined,
        ),
        const SizedBox(height: Space.lg),
        if (_error case final e?)
          Text(
            describeError(l10n, e),
            style: TextStyle(color: context.palette.danger),
          ),
        AsyncValueView(
          value: ref.watch(connectStatusProvider),
          onRetry: () => ref.invalidate(connectStatusProvider),
          data: (status) => status == null
              ? EmptyState(
                  icon: Icons.sms_outlined,
                  title: l10n.connectOfflineTitle,
                  body: l10n.connectOfflineBody,
                )
              : _body(context, status),
        ),
      ],
    );
  }

  Widget _body(BuildContext context, ConnectStatus s) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final p = context.palette;
    final (stateText, stateColor, stateIcon) = !s.receiving
        ? (l10n.connectNotProvisioned, p.textSecondary, Icons.hourglass_empty)
        : !s.sending
        ? (l10n.connectReceivingOnly, p.signal, Icons.call_received)
        : s.lastAcceptance == null
        ? (l10n.connectNotYetConfirmed, p.signal, Icons.pending_outlined)
        : (
            l10n.connectConfirmed(practiceDate(context, s.lastAcceptance!)),
            p.success,
            Icons.check_circle_outline,
          );
    String code(String? value) => value ?? l10n.connectNotAssigned;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AdhyayCard(
          child: Row(
            children: [
              Icon(stateIcon, color: stateColor),
              const SizedBox(width: Space.md),
              Expanded(child: Text(stateText, style: text.bodyLarge)),
            ],
          ),
        ),
        const SizedBox(height: Space.md),
        Semantics(
          header: true,
          child: Text(l10n.connectCodes, style: text.titleLarge),
        ),
        ListTile(
          title: Text(l10n.connectShortCode),
          trailing: Text(code(s.shortCode)),
        ),
        ListTile(
          title: Text(l10n.connectKeyword),
          trailing: Text(code(s.keyword)),
        ),
        ListTile(
          title: Text(l10n.connectUssd),
          trailing: Text(code(s.ussdCode)),
        ),
        if (s.ussdCode != null)
          Text(l10n.connectUssdHow(s.ussdCode!), style: text.bodyMedium),
        const SizedBox(height: Space.md),
        Semantics(
          header: true,
          child: Text(l10n.connectCommands, style: text.titleLarge),
        ),
        Text(l10n.connectCommandsHelp, style: text.bodySmall),
        for (final (command, meaning) in [
          ('SUBJECT', l10n.connectCmdSubject),
          ('QUIZ / NEXT', l10n.connectCmdQuiz),
          ('A, B, C, D', l10n.connectCmdAnswer),
          ('ASK …', l10n.connectCmdAsk),
          ('SCORE', l10n.connectCmdScore),
          ('LANG BN / LANG EN', l10n.connectCmdLang),
          ('DAILY ON / OFF', l10n.connectCmdDaily),
          ('STOP / START', l10n.connectCmdStop),
        ])
          ListTile(
            dense: true,
            title: Text(s.keyword == null ? command : '${s.keyword} $command'),
            subtitle: Text(meaning),
          ),
        const SizedBox(height: Space.md),
        Semantics(
          header: true,
          child: Text(l10n.connectLinkTitle, style: text.titleLarge),
        ),
        Text(l10n.connectLinkWhy, style: text.bodyMedium),
        const SizedBox(height: Space.sm),
        if (s.phones.isEmpty) ...[
          if (_code case final c?)
            AdhyayCard(
              emphasis: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.connectSend, style: text.labelLarge),
                  SelectableText(c.smsText, style: text.headlineSmall),
                  Text(
                    c.shortCode == null
                        ? l10n.connectNoShortCodeYet
                        : l10n.connectTo(c.shortCode!),
                    style: text.bodyMedium,
                  ),
                  Text(l10n.connectCodeExpiry, style: text.bodySmall),
                ],
              ),
            ),
          FilledButton.icon(
            onPressed: _busy || !s.receiving
                ? null
                : () => _run((repo) async {
                    final c = await repo.linkCode();
                    if (mounted) setState(() => _code = c);
                  }),
            icon: const Icon(Icons.link),
            label: Text(l10n.connectGetCode),
          ),
          if (!s.receiving)
            Text(l10n.connectLinkUnavailable, style: text.bodySmall),
        ],
        for (final phone in s.phones)
          AdhyayCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.connectLinkedPhone(phone.phone),
                  style: text.titleMedium,
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(l10n.connectDaily),
                  subtitle: Text(l10n.connectDailyNote),
                  value: phone.dailyQuiz,
                  onChanged: !phone.optedIn || _busy
                      ? null
                      : (on) => _run((repo) async {
                          await repo.preferences(dailyQuiz: on);
                          ref.invalidate(connectStatusProvider);
                        }),
                ),
                Text(
                  phone.optedIn ? l10n.connectOptedIn : l10n.connectOptedOut,
                  style: text.bodyMedium,
                ),
                Wrap(
                  spacing: Space.sm,
                  children: [
                    if (phone.optedIn)
                      OutlinedButton(
                        onPressed: _busy
                            ? null
                            : () => _run((repo) async {
                                await repo.preferences(stop: true);
                                ref.invalidate(connectStatusProvider);
                              }),
                        child: Text(l10n.connectStop),
                      ),
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => _run((repo) async {
                              await repo.preferences(unlink: true);
                              ref.invalidate(connectStatusProvider);
                            }),
                      child: Text(l10n.connectUnlink),
                    ),
                  ],
                ),
              ],
            ),
          ),
        const SizedBox(height: Space.md),
        Semantics(
          header: true,
          child: Text(l10n.connectHistory, style: text.titleLarge),
        ),
        AsyncValueView(
          value: ref.watch(connectHistoryProvider),
          compact: true,
          onRetry: () => ref.invalidate(connectHistoryProvider),
          data: (events) => events.isEmpty
              ? Text(l10n.connectHistoryEmpty, style: text.bodyMedium)
              : Column(
                  children: [
                    for (final e in events)
                      ListTile(
                        dense: true,
                        leading: Icon(
                          e.incoming ? Icons.call_received : Icons.call_made,
                        ),
                        title: Text(
                          '${e.channel.toUpperCase()} · ${e.command ?? '—'}',
                        ),
                        subtitle: Text(
                          '${practiceDate(context, e.at)} · ${outcomeText(l10n, e)}',
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

String outcomeText(AppLocalizations l10n, ConnectEvent e) =>
    switch (e.delivery ?? e.outcome) {
      'DELIVERED' => l10n.connectDelivered,
      'accepted' => l10n.connectAccepted,
      'not_sent' => l10n.connectNotSent,
      'processed' || 'received' => l10n.connectReceived,
      'rejected' || 'transient_error' || 'link_failed' => l10n.connectFailed,
      final other => other,
    };

/// Preserves the H-01 AppLink screen presentation unchanged during U-02D.
class _ConnectPage extends StatelessWidget {
  const _ConnectPage({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: AuroraBackdrop(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final measure = constraints.maxWidth >= Breakpoints.wide
                ? Breakpoints.mainColumn + Space.xxl + Breakpoints.asideColumn
                : Space.maxContentWidth;
            final side = math.max(
              Space.gutter,
              (constraints.maxWidth - measure) / 2,
            );
            return ListView(
              padding: EdgeInsets.fromLTRB(side, Space.lg, side, Space.xxl),
              children: children,
            );
          },
        ),
      ),
    );
  }
}

class _ConnectIntro extends StatelessWidget {
  const _ConnectIntro({
    required this.title,
    required this.description,
    required this.icon,
  });

  final String title;
  final String description;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final text = Theme.of(context).textTheme;
    return AuroraGlassPanel(
      strong: true,
      frosted: false,
      padding: const EdgeInsets.all(Space.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: p.actionSoft,
                borderRadius: BorderRadius.circular(Radii.control),
              ),
              child: Padding(
                padding: const EdgeInsets.all(Space.sm),
                child: Icon(icon, color: p.actionInk),
              ),
            ),
          ),
          const SizedBox(height: Space.md),
          Semantics(
            header: true,
            child: Text(
              title,
              style: text.headlineMedium,
              textScaler: headingScaler(context),
            ),
          ),
          const SizedBox(height: Space.xs),
          Text(description, style: text.bodyMedium),
        ],
      ),
    );
  }
}
