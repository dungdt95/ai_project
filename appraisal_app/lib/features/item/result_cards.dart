import 'package:flutter/material.dart';

import '../../models/analysis_modules.dart';
import '../../models/analysis_result.dart';
import '../../models/identify_result.dart';
import '../shared/status_tone.dart';

/// Thẻ có tiêu đề + biểu tượng, dùng chung cho các module kết quả.
class ResultCard extends StatelessWidget {
  const ResultCard({
    super.key,
    required this.icon,
    required this.title,
    required this.children,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final List<Widget> children;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(title, style: theme.textTheme.titleMedium),
                      ?trailing,
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ...children,
          ],
        ),
      ),
    );
  }
}

/// Nhãn nhỏ: màu + biểu tượng + chữ.
class ToneChip extends StatelessWidget {
  const ToneChip({super.key, required this.label, required this.tone});

  final String label;
  final StatusTone tone;

  @override
  Widget build(BuildContext context) {
    final style = toneStyle(context, tone);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: style.background,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(style.icon, size: 16, color: style.foreground),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              style: TextStyle(color: style.foreground, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}

/// Dòng danh sách có dấu đầu dòng, cho phép xuống dòng.
class BulletText extends StatelessWidget {
  const BulletText(this.text, {super.key, this.icon});

  final String text;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 3, right: 8),
            child: Icon(icon ?? Icons.circle, size: icon == null ? 6 : 16),
          ),
          Expanded(child: Text(text)),
        ],
      ),
    );
  }
}

StatusTone bandTone(ConfidenceBand band) => switch (band) {
  ConfidenceBand.high => StatusTone.good,
  ConfidenceBand.medium => StatusTone.caution,
  ConfidenceBand.low => StatusTone.danger,
};

class IdentifyCard extends StatelessWidget {
  const IdentifyCard({super.key, required this.identify});

  final IdentifyResult identify;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final band = ConfidenceBand.of(identify.identifyConfidence);
    final facts = <String>[
      if (identify.scientificName != null)
        'Tên khoa học: ${identify.scientificName}',
      if (identify.variety != null) 'Giống/dòng: ${identify.variety}',
      if (identify.brand != null) 'Hãng: ${identify.brand}',
      if (identify.model != null) 'Mẫu: ${identify.model}',
    ];
    return ResultCard(
      icon: Icons.search,
      title: 'Nhận dạng',
      trailing: ToneChip(
        label: 'Chắc chắn: ${band.label}',
        tone: bandTone(band),
      ),
      children: [
        Text(identify.name, style: theme.textTheme.titleLarge),
        for (final f in facts) Text(f),
        if (identify.keyFeatures.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final f in identify.keyFeatures) Chip(label: Text(f)),
            ],
          ),
        ],
      ],
    );
  }
}

StatusTone _healthTone(HealthStatus s) => switch (s) {
  HealthStatus.healthy => StatusTone.good,
  HealthStatus.minorIssues => StatusTone.caution,
  HealthStatus.unhealthy => StatusTone.caution,
  HealthStatus.critical => StatusTone.danger,
  HealthStatus.unknown => StatusTone.neutral,
};

StatusTone _urgencyTone(Urgency u) => switch (u) {
  Urgency.urgent => StatusTone.danger,
  Urgency.soon => StatusTone.caution,
  Urgency.monitor => StatusTone.neutral,
  Urgency.none => StatusTone.good,
};

StatusTone _severityTone(Severity s) => switch (s) {
  Severity.high => StatusTone.danger,
  Severity.medium => StatusTone.caution,
  Severity.low => StatusTone.neutral,
};

/// Nút "Xem ảnh" chỉ hiện khi `photoIndex` trỏ được tới một ảnh còn tồn tại.
typedef ViewPhoto = void Function(int photoIndex);

class HealthCard extends StatelessWidget {
  const HealthCard({
    super.key,
    required this.health,
    required this.canView,
    required this.onViewPhoto,
  });

  final HealthModule health;
  final bool Function(int? photoIndex) canView;
  final ViewPhoto onViewPhoto;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final actions = [...health.actions]
      ..sort((a, b) => a.priority.index.compareTo(b.priority.index));
    return ResultCard(
      icon: Icons.monitor_heart_outlined,
      title: 'Sức khoẻ',
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ToneChip(
              label: health.status.label,
              tone: _healthTone(health.status),
            ),
            ToneChip(
              label: health.urgency.label,
              tone: _urgencyTone(health.urgency),
            ),
          ],
        ),
        if (health.issues.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text('Vấn đề quan sát được', style: theme.textTheme.titleSmall),
          for (final i in health.issues)
            _IssueTile(
              name: i.name,
              evidence: i.evidence,
              extra: i.likelyCauses.isEmpty
                  ? null
                  : 'Có thể do: ${i.likelyCauses.join('; ')}',
              chip: ToneChip(
                label: 'Mức ${i.severity.label.toLowerCase()}',
                tone: _severityTone(i.severity),
              ),
              photoIndex: canView(i.photoIndex) ? i.photoIndex : null,
              onViewPhoto: onViewPhoto,
            ),
        ],
        if (actions.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text('Việc nên làm', style: theme.textTheme.titleSmall),
          for (final a in actions)
            BulletText(
              '${a.priority.label}: ${a.text}',
              icon: a.priority == ActionPriority.now
                  ? Icons.priority_high
                  : Icons.arrow_right,
            ),
        ],
      ],
    );
  }
}

class _IssueTile extends StatelessWidget {
  const _IssueTile({
    required this.name,
    required this.evidence,
    this.extra,
    this.chip,
    this.photoIndex,
    required this.onViewPhoto,
  });

  final String name;
  final String evidence;
  final String? extra;
  final Widget? chip;
  final int? photoIndex;
  final ViewPhoto onViewPhoto;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(name, style: theme.textTheme.titleSmall),
              ?chip,
            ],
          ),
          if (evidence.isNotEmpty) Text(evidence),
          if (extra != null)
            Text(
              extra!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          if (photoIndex != null)
            TextButton.icon(
              onPressed: () => onViewPhoto(photoIndex!),
              icon: const Icon(Icons.image_outlined),
              label: Text('Xem ảnh $photoIndex'),
            ),
        ],
      ),
    );
  }
}

class ConditionCard extends StatelessWidget {
  const ConditionCard({
    super.key,
    required this.condition,
    required this.canView,
    required this.onViewPhoto,
  });

  final ConditionModule condition;
  final bool Function(int? photoIndex) canView;
  final ViewPhoto onViewPhoto;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final grade = condition.grade;
    return ResultCard(
      icon: Icons.checkroom_outlined,
      title: 'Tình trạng',
      trailing: ToneChip(
        label: grade == null ? 'Chưa xác định' : 'Hạng ${grade.letter}',
        tone: switch (grade) {
          ConditionGrade.a || ConditionGrade.b => StatusTone.good,
          ConditionGrade.c || ConditionGrade.d => StatusTone.caution,
          ConditionGrade.e => StatusTone.danger,
          null => StatusTone.neutral,
        },
      ),
      children: [
        if (grade != null) Text(grade.label, style: theme.textTheme.titleSmall),
        if (condition.description.isNotEmpty) Text(condition.description),
        for (final d in condition.defects)
          _IssueTile(
            name: d.text,
            evidence: '',
            photoIndex: canView(d.photoIndex) ? d.photoIndex : null,
            onViewPhoto: onViewPhoto,
          ),
      ],
    );
  }
}

StatusTone _verdictTone(AuthVerdict v) => switch (v) {
  AuthVerdict.likelyAuthentic => StatusTone.good,
  AuthVerdict.suspicious => StatusTone.caution,
  AuthVerdict.likelyFake => StatusTone.danger,
  AuthVerdict.inconclusive => StatusTone.neutral,
};

StatusTone _checkpointTone(CheckpointResult r) => switch (r) {
  CheckpointResult.pass => StatusTone.good,
  CheckpointResult.concern => StatusTone.caution,
  CheckpointResult.fail => StatusTone.danger,
  CheckpointResult.notVisible => StatusTone.neutral,
};

class AuthenticityCard extends StatelessWidget {
  const AuthenticityCard({
    super.key,
    required this.authenticity,
    required this.canView,
    required this.onViewPhoto,
  });

  final AuthenticityModule authenticity;
  final bool Function(int? photoIndex) canView;
  final ViewPhoto onViewPhoto;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ResultCard(
      icon: Icons.verified_outlined,
      title: 'Xác thực',
      children: [
        ToneChip(
          label: authenticity.verdict.label,
          tone: _verdictTone(authenticity.verdict),
        ),
        if (authenticity.checkpoints.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text('Điểm kiểm tra', style: theme.textTheme.titleSmall),
          for (final c in authenticity.checkpoints)
            _IssueTile(
              name: c.name,
              evidence: c.observation,
              chip: ToneChip(
                label: c.result.label,
                tone: _checkpointTone(c.result),
              ),
              photoIndex: canView(c.photoIndex) ? c.photoIndex : null,
              onViewPhoto: onViewPhoto,
            ),
        ],
        if (authenticity.redFlags.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text('Dấu hiệu đáng ngờ', style: theme.textTheme.titleSmall),
          for (final f in authenticity.redFlags)
            BulletText(f, icon: Icons.flag_outlined),
        ],
      ],
    );
  }
}

class CareCard extends StatelessWidget {
  const CareCard({super.key, required this.care});

  final CareModule care;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ResultCard(
      icon: Icons.spa_outlined,
      title: 'Chăm sóc & cảnh báo',
      children: [
        if (care.warnings.isNotEmpty) ...[
          Text('Cảnh báo', style: theme.textTheme.titleSmall),
          for (final w in care.warnings)
            BulletText(w, icon: Icons.warning_amber_rounded),
          const SizedBox(height: 8),
        ],
        if (care.tips.isNotEmpty) ...[
          Text('Gợi ý chăm sóc', style: theme.textTheme.titleSmall),
          for (final t in care.tips) BulletText(t),
        ],
        if (care.warnings.isEmpty && care.tips.isEmpty)
          const Text('Chưa có gợi ý chăm sóc.'),
      ],
    );
  }
}
