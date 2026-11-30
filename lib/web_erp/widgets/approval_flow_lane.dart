import 'package:flutter/material.dart';

import 'package:mayabela/theme/classroom_palette.dart';
import 'package:mayabela/web_erp/theme/web_erp_theme.dart';

/// Visual tone for one office in an approval path.
enum ApprovalFlowTone {
  start,
  action,
  finish,
  save,
  muted,
}

/// One box in Teacher → Reviewer → Approver → Parents (or a similar chain).
class ApprovalFlowStep {
  const ApprovalFlowStep({
    required this.title,
    required this.icon,
    this.caption,
    this.child,
    this.tone = ApprovalFlowTone.action,
    this.selected = true,
    this.onToggle,
  });

  final String title;
  final IconData icon;
  final String? caption;
  final Widget? child;
  final ApprovalFlowTone tone;
  final bool selected;
  final ValueChanged<bool>? onToggle;
}

/// Horizontal (or stacked) path with numbered cards and arrows between them.
class ApprovalFlowLane extends StatelessWidget {
  const ApprovalFlowLane({
    super.key,
    required this.steps,
    this.footer,
  });

  final List<ApprovalFlowStep> steps;
  final Widget? footer;

  static const double wideBreakpoint = 960;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= wideBreakpoint && steps.length <= 5;
        final children = <Widget>[];
        for (var i = 0; i < steps.length; i++) {
          if (i > 0) {
            children.add(_FlowArrow(vertical: !wide));
          }
          final card = _FlowStepCard(index: i + 1, step: steps[i]);
          children.add(wide ? Expanded(child: card) : card);
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (wide)
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: children,
              )
            else
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: children,
              ),
            if (footer != null) ...[
              const SizedBox(height: 16),
              footer!,
            ],
          ],
        );
      },
    );
  }
}

class _FlowArrow extends StatelessWidget {
  const _FlowArrow({required this.vertical});

  final bool vertical;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: vertical ? 0 : 6,
        vertical: vertical ? 8 : 0,
      ),
      child: Icon(
        vertical ? Icons.south_rounded : Icons.east_rounded,
        color: ClassroomPalette.teal,
        size: 28,
      ),
    );
  }
}

class _FlowStepCard extends StatelessWidget {
  const _FlowStepCard({required this.index, required this.step});

  final int index;
  final ApprovalFlowStep step;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final included = step.selected;
    final colors = _palette(scheme);
    final fill = included ? colors.fill : scheme.surfaceContainerLowest;
    final border = included ? colors.border : ClassroomPalette.line;
    final ink = included ? colors.ink : ClassroomPalette.muted;

    Widget body = AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border, width: included ? 1.4 : 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 12,
                backgroundColor: included ? colors.badge : ClassroomPalette.line,
                foregroundColor: included ? colors.onBadge : ClassroomPalette.muted,
                child: Text(
                  '$index',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Icon(step.icon, size: 18, color: ink),
              const Spacer(),
              if (step.onToggle != null)
                SizedBox(
                  height: 24,
                  width: 24,
                  child: Checkbox(
                    value: included,
                    visualDensity: VisualDensity.compact,
                    onChanged: (value) {
                      if (value == null) return;
                      step.onToggle!(value);
                    },
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            step.title,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 13,
              color: ink,
            ),
          ),
          if (step.caption != null) ...[
            const SizedBox(height: 4),
            Text(
              step.caption!,
              style: TextStyle(
                fontSize: 12,
                height: 1.3,
                color: ClassroomPalette.mutedOf(context),
              ),
            ),
          ],
          if (step.child != null) ...[
            const SizedBox(height: 8),
            step.child!,
          ],
        ],
      ),
    );

    if (step.onToggle != null) {
      body = Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => step.onToggle!(!included),
          child: body,
        ),
      );
    }

    return body;
  }

  _StepPalette _palette(ColorScheme scheme) {
    switch (step.tone) {
      case ApprovalFlowTone.start:
        return _StepPalette(
          fill: const Color(0xFFEEF6FF),
          border: ClassroomPalette.blue.withValues(alpha: 0.35),
          badge: ClassroomPalette.blue,
          onBadge: Colors.white,
          ink: ClassroomPalette.navy,
        );
      case ApprovalFlowTone.action:
        return _StepPalette(
          fill: const Color(0xFFE6F4EA),
          border: ClassroomPalette.teal.withValues(alpha: 0.4),
          badge: ClassroomPalette.teal,
          onBadge: Colors.white,
          ink: const Color(0xFF0D5C53),
        );
      case ApprovalFlowTone.finish:
        return _StepPalette(
          fill: const Color(0xFFFFF8E1),
          border: ClassroomPalette.amber.withValues(alpha: 0.45),
          badge: ClassroomPalette.orange,
          onBadge: Colors.white,
          ink: const Color(0xFF8A4B08),
        );
      case ApprovalFlowTone.save:
        return _StepPalette(
          fill: scheme.primaryContainer,
          border: scheme.primary.withValues(alpha: 0.45),
          badge: scheme.primary,
          onBadge: scheme.onPrimary,
          ink: WebErpTheme.paperInk,
        );
      case ApprovalFlowTone.muted:
        return _StepPalette(
          fill: ClassroomPalette.stream,
          border: ClassroomPalette.line,
          badge: ClassroomPalette.muted,
          onBadge: Colors.white,
          ink: ClassroomPalette.muted,
        );
    }
  }
}

class _StepPalette {
  const _StepPalette({
    required this.fill,
    required this.border,
    required this.badge,
    required this.onBadge,
    required this.ink,
  });

  final Color fill;
  final Color border;
  final Color badge;
  final Color onBadge;
  final Color ink;
}
