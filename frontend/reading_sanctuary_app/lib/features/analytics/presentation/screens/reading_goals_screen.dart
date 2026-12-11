import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../../../core/analytics3d/analytics_3d_stage.dart';
import '../../../../core/analytics3d/analytics_scene_controller.dart';
import '../../../../core/rendering3d/sanctuary_backend.dart';
import '../../../../core/widgets/clay_components.dart';
import '../../application/analytics_providers.dart';
import '../../data/models/reading_goal.dart';

class ReadingGoalsScreen extends ConsumerStatefulWidget {
  const ReadingGoalsScreen({super.key});

  @override
  ConsumerState<ReadingGoalsScreen> createState() => _ReadingGoalsScreenState();
}

class _ReadingGoalsScreenState extends ConsumerState<ReadingGoalsScreen> {
  final DateFormat _dateFormat = DateFormat('yyyy-MM-dd');
  late final Analytics3DSceneController _sceneController =
      Analytics3DSceneController(sceneId: SanctuarySceneId.goalsGallery);

  @override
  void dispose() {
    _sceneController.onDispose();
    super.dispose();
  }

  void _syncGoalsScene(List<ReadingGoalResponse> goals) {
    final payloads = <Map<String, dynamic>>[];
    for (final g in goals) {
      final p = ref.read(goalProgressProvider(g.id)).valueOrNull;
      payloads.add({
        'id': g.id,
        'goalType': g.goalType.name,
        'targetValue': g.targetValue,
        'currentValue': p?.currentValue ?? 0,
        'percentage': p?.percentage ?? 0.0,
        'completed': p?.completed ?? false,
      });
    }
    _sceneController.updateSceneData({'goals': payloads});
  }

  @override
  Widget build(BuildContext context) {
    final goalsAsync = ref.watch(readingGoalsProvider);

    return Scaffold(
      backgroundColor: const Color(0xFFF0ECFB),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        automaticallyImplyLeading: false,
        titleSpacing: 16,
        title: Row(
          children: [
            _GoalHeaderButton(
              icon: Icons.arrow_back_rounded,
              tooltip: 'Back',
              onPressed: () =>
                  context.canPop() ? context.pop() : context.go('/statistics'),
            ),
            const SizedBox(width: 12),
            Flexible(
                child: Text(
              'Reading Goals',
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.inter(
                color: ClayColors.textDark,
                fontWeight: FontWeight.w900,
                fontSize: 23,
              ),
            )),
          ],
        ),
        actions: [
          _GoalHeaderButton(
            icon: Icons.add_rounded,
            tooltip: 'Add goal',
            primary: true,
            onPressed: () => _showGoalDialog(context),
          ),
          const SizedBox(width: 16),
        ],
      ),
      body: goalsAsync.when(
        data: (goals) {
          if (goals.isEmpty) {
            return LayoutBuilder(
              builder: (context, constraints) => SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                      minHeight: (constraints.maxHeight - 56)
                          .clamp(0.0, double.infinity)),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 380),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Stack(
                            clipBehavior: Clip.none,
                            children: [
                              ClayCard(
                                color: const Color(0xFFFFF3D6),
                                borderRadius: 100,
                                padding: const EdgeInsets.all(29),
                                child: Icon(Icons.track_changes_rounded,
                                    size: 86, color: ClayColors.primaryPurple),
                              ),
                              Positioned(
                                  right: -16,
                                  top: -8,
                                  child: Icon(Icons.auto_awesome,
                                      color: ClayColors.coral, size: 30)),
                              Positioned(
                                  left: -12,
                                  bottom: 5,
                                  child: Icon(Icons.auto_awesome,
                                      color: Color(0xFFE6AD51), size: 20)),
                            ],
                          ),
                          const SizedBox(height: 34),
                          Text('No Reading Goals Yet',
                              textAlign: TextAlign.center,
                              style: GoogleFonts.inter(
                                  color: ClayColors.textDark,
                                  fontWeight: FontWeight.w900,
                                  fontSize: 25)),
                          const SizedBox(height: 12),
                          Text(
                              'Set targets for reading minutes, completed books, or listening time.',
                              textAlign: TextAlign.center,
                              style: GoogleFonts.inter(
                                  color: ClayColors.textMuted, fontSize: 16)),
                          const SizedBox(height: 28),
                          ClayPillButton(
                            text: 'Create Your First Goal',
                            icon: Icons.add_rounded,
                            height: 50,
                            fontSize: 15,
                            onTap: () => _showGoalDialog(context),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          }

          final activeGoals = goals.where((g) => g.active).toList();
          final pastGoals = goals.where((g) => !g.active).toList();

          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _syncGoalsScene(goals);
          });

          return ListView(
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
            padding: const EdgeInsets.all(20),
            children: [
              Analytics3DStage(
                controller: _sceneController,
                title: '3D Goal Achievement Gallery',
                subtitle:
                    'Physical slotted goal shelves & illuminated progress rings',
                badgeText: '${activeGoals.length} active',
                supportsOrtho: false,
                height: 210,
                accessibleSummaryRows: [
                  for (final g in activeGoals)
                    (
                      label: '${g.periodType.displayName} ${g.goalType.displayName}',
                      value:
                          '${ref.watch(goalProgressProvider(g.id)).valueOrNull?.currentValue ?? 0} / ${g.targetValue} ${g.goalType.unit}'
                    ),
                ],
                fallbackChild: Container(
                  color: const Color(0xFFF4EFFB),
                  alignment: Alignment.center,
                  child: Text(
                    '${activeGoals.length} active reading goals',
                    style: GoogleFonts.inter(
                      fontWeight: FontWeight.w700,
                      color: ClayColors.textDark,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              if (activeGoals.isNotEmpty) ...[
                _buildSectionHeader('Active Goals (${activeGoals.length})'),
                const SizedBox(height: 10),
                ...activeGoals.map((g) => _buildGoalCard(context, g)),
                const SizedBox(height: 24),
              ],
              if (pastGoals.isNotEmpty) ...[
                _buildSectionHeader(
                    'Past & Inactive Goals (${pastGoals.length})'),
                const SizedBox(height: 10),
                ...pastGoals.map((g) => _buildGoalCard(context, g)),
              ],
            ],
          );
        },
        loading: () => const Center(
          child: CircularProgressIndicator(color: ClayColors.deepPurple),
        ),
        error: (e, _) => Center(
          child: Text(
            'Failed to load goals: $e',
            style: GoogleFonts.inter(color: ClayColors.coral),
          ),
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Text(
      title,
      style: GoogleFonts.inter(
        color: ClayColors.textDark,
        fontWeight: FontWeight.w800,
        fontSize: 15,
      ),
    );
  }

  Widget _buildGoalCard(BuildContext context, ReadingGoalResponse goal) {
    final progressAsync = ref.watch(goalProgressProvider(goal.id));

    return ClayCard(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${goal.periodType.displayName} ${goal.goalType.displayName}',
                      style: GoogleFonts.inter(
                        color: ClayColors.textDark,
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${_dateFormat.format(goal.startDate)} to ${_dateFormat.format(goal.endDate)}',
                      style: GoogleFonts.inter(
                        color: ClayColors.textMuted,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                icon: const Icon(Icons.more_vert_rounded,
                    color: ClayColors.textDark, size: 20),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16)),
                onSelected: (val) {
                  if (val == 'edit') {
                    _showGoalDialog(context, existingGoal: goal);
                  } else if (val == 'delete') {
                    _confirmDelete(context, goal.id);
                  }
                },
                itemBuilder: (context) => [
                  const PopupMenuItem(value: 'edit', child: Text('Edit Goal')),
                  const PopupMenuItem(
                      value: 'delete',
                      child: Text('Delete Goal',
                          style: TextStyle(color: Colors.redAccent))),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          progressAsync.when(
            data: (progress) {
              final pct = (progress.percentage / 100.0).clamp(0.0, 1.0);
              final isDone = progress.completed;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '${progress.currentValue} / ${goal.targetValue} ${goal.goalType.unit}',
                        style: GoogleFonts.inter(
                          color: ClayColors.textMuted,
                          fontWeight: FontWeight.w600,
                          fontSize: 12.5,
                        ),
                      ),
                      Text(
                        '${progress.percentage.toStringAsFixed(0)}%',
                        style: GoogleFonts.inter(
                          color: isDone
                              ? const Color(0xFF2E9E67)
                              : ClayColors.coral,
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: pct,
                      minHeight: 8,
                      backgroundColor: const Color(0xFFDDD2F5),
                      valueColor: AlwaysStoppedAnimation<Color>(
                        isDone ? const Color(0xFF2E9E67) : ClayColors.coral,
                      ),
                    ),
                  ),
                  if (progress.message.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      progress.message,
                      style: GoogleFonts.inter(
                        color: isDone
                            ? const Color(0xFF2E9E67)
                            : ClayColors.textMuted,
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ],
              );
            },
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: LinearProgressIndicator(
                backgroundColor: Color(0xFFDDD2F5),
                valueColor:
                    AlwaysStoppedAnimation<Color>(ClayColors.deepPurple),
              ),
            ),
            error: (_, __) => Text(
              'Target: ${goal.targetValue} ${goal.goalType.unit}',
              style:
                  GoogleFonts.inter(color: ClayColors.textMuted, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }

  void _confirmDelete(BuildContext context, String goalId) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text('Delete Goal?',
            style: GoogleFonts.inter(
                color: ClayColors.textDark, fontWeight: FontWeight.w800)),
        content: Text(
          'Are you sure you want to delete this reading goal? This action cannot be undone.',
          style: GoogleFonts.inter(color: ClayColors.textMuted),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('Cancel',
                style: GoogleFonts.inter(
                    color: ClayColors.textMuted, fontWeight: FontWeight.w600)),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await ref.read(readingGoalsProvider.notifier).deleteGoal(goalId);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16)),
            ),
            child: Text('Delete',
                style: GoogleFonts.inter(
                    color: Colors.white, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }

  void _showGoalDialog(BuildContext context,
      {ReadingGoalResponse? existingGoal}) {
    GoalType selectedType = existingGoal?.goalType ?? GoalType.READING_MINUTES;
    GoalPeriod selectedPeriod = existingGoal?.periodType ?? GoalPeriod.DAILY;
    final targetController = TextEditingController(
      text: existingGoal?.targetValue.toString() ??
          (selectedType == GoalType.BOOKS_COMPLETED ? '1' : '30'),
    );

    final now = DateTime.now();
    DateTime startDate = existingGoal?.startDate ?? now;
    DateTime endDate =
        existingGoal?.endDate ?? _calculateDefaultEndDate(now, selectedPeriod);

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          return AlertDialog(
            backgroundColor: Colors.white,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
            title: Text(
              existingGoal != null
                  ? 'Edit Reading Goal'
                  : 'Create Reading Goal',
              style: GoogleFonts.inter(
                  color: ClayColors.textDark,
                  fontWeight: FontWeight.w800,
                  fontSize: 18),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Goal Type',
                      style: GoogleFonts.inter(
                          color: ClayColors.textMuted,
                          fontSize: 12,
                          fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<GoalType>(
                    initialValue: selectedType,
                    dropdownColor: Colors.white,
                    decoration: InputDecoration(
                      filled: true,
                      fillColor: const Color(0xFFFAF7FE),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide:
                              const BorderSide(color: Color(0xFFDDD2F5))),
                      enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide:
                              const BorderSide(color: Color(0xFFDDD2F5))),
                    ),
                    items: GoalType.values.map((t) {
                      return DropdownMenuItem(
                          value: t,
                          child: Text(t.displayName,
                              style: GoogleFonts.inter(
                                  color: ClayColors.textDark,
                                  fontWeight: FontWeight.w600)));
                    }).toList(),
                    onChanged: (val) {
                      if (val != null) setDialogState(() => selectedType = val);
                    },
                  ),
                  const SizedBox(height: 14),
                  Text('Period',
                      style: GoogleFonts.inter(
                          color: ClayColors.textMuted,
                          fontSize: 12,
                          fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<GoalPeriod>(
                    initialValue: selectedPeriod,
                    dropdownColor: Colors.white,
                    decoration: InputDecoration(
                      filled: true,
                      fillColor: const Color(0xFFFAF7FE),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide:
                              const BorderSide(color: Color(0xFFDDD2F5))),
                      enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide:
                              const BorderSide(color: Color(0xFFDDD2F5))),
                    ),
                    items: GoalPeriod.values.map((p) {
                      return DropdownMenuItem(
                          value: p,
                          child: Text(p.displayName,
                              style: GoogleFonts.inter(
                                  color: ClayColors.textDark,
                                  fontWeight: FontWeight.w600)));
                    }).toList(),
                    onChanged: (val) {
                      if (val != null) {
                        setDialogState(() {
                          selectedPeriod = val;
                          endDate = _calculateDefaultEndDate(startDate, val);
                        });
                      }
                    },
                  ),
                  const SizedBox(height: 14),
                  Text('Target (${selectedType.unit})',
                      style: GoogleFonts.inter(
                          color: ClayColors.textMuted,
                          fontSize: 12,
                          fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  TextField(
                    controller: targetController,
                    keyboardType: TextInputType.number,
                    style: GoogleFonts.inter(
                        color: ClayColors.textDark,
                        fontWeight: FontWeight.w600),
                    decoration: InputDecoration(
                      filled: true,
                      fillColor: const Color(0xFFFAF7FE),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide:
                              const BorderSide(color: Color(0xFFDDD2F5))),
                      enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide:
                              const BorderSide(color: Color(0xFFDDD2F5))),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Start Date',
                                style: GoogleFonts.inter(
                                    color: ClayColors.textMuted,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600)),
                            const SizedBox(height: 4),
                            TextButton.icon(
                              onPressed: () async {
                                final d = await showDatePicker(
                                  context: ctx,
                                  initialDate: startDate,
                                  firstDate: DateTime(2020),
                                  lastDate: DateTime(2035),
                                );
                                if (d != null) {
                                  setDialogState(() {
                                    startDate = d;
                                    endDate = _calculateDefaultEndDate(
                                        d, selectedPeriod);
                                  });
                                }
                              },
                              icon: const Icon(Icons.calendar_today_rounded,
                                  size: 14, color: ClayColors.deepPurple),
                              label: Text(_dateFormat.format(startDate),
                                  style: GoogleFonts.inter(
                                      color: ClayColors.textDark,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600)),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('End Date',
                                style: GoogleFonts.inter(
                                    color: ClayColors.textMuted,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600)),
                            const SizedBox(height: 4),
                            TextButton.icon(
                              onPressed: () async {
                                final d = await showDatePicker(
                                  context: ctx,
                                  initialDate: endDate,
                                  firstDate: startDate,
                                  lastDate: DateTime(2035),
                                );
                                if (d != null)
                                  setDialogState(() => endDate = d);
                              },
                              icon: const Icon(Icons.event_rounded,
                                  size: 14, color: ClayColors.deepPurple),
                              label: Text(_dateFormat.format(endDate),
                                  style: GoogleFonts.inter(
                                      color: ClayColors.textDark,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600)),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text('Cancel',
                    style: GoogleFonts.inter(
                        color: ClayColors.textMuted,
                        fontWeight: FontWeight.w600)),
              ),
              ElevatedButton(
                onPressed: () async {
                  final target = int.tryParse(targetController.text) ?? 1;
                  final req = ReadingGoalRequest(
                    goalType: selectedType,
                    targetValue: target,
                    periodType: selectedPeriod,
                    startDate: _dateFormat.format(startDate),
                    endDate: _dateFormat.format(endDate),
                  );

                  Navigator.pop(ctx);
                  if (existingGoal != null) {
                    await ref
                        .read(readingGoalsProvider.notifier)
                        .updateGoal(existingGoal.id, req);
                  } else {
                    await ref
                        .read(readingGoalsProvider.notifier)
                        .createGoal(req);
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: ClayColors.deepPurple,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16)),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                ),
                child: Text(
                  existingGoal != null ? 'Save' : 'Create',
                  style: GoogleFonts.inter(
                      color: Colors.white, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  DateTime _calculateDefaultEndDate(DateTime start, GoalPeriod period) {
    switch (period) {
      case GoalPeriod.DAILY:
        return start;
      case GoalPeriod.MONTHLY:
        final nextMonth = DateTime(start.year, start.month + 1, 1);
        return nextMonth.subtract(const Duration(days: 1));
      case GoalPeriod.YEARLY:
        return DateTime(start.year, 12, 31);
    }
  }
}

class _GoalHeaderButton extends StatelessWidget {
  const _GoalHeaderButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.primary = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final bool primary;

  @override
  Widget build(BuildContext context) => ClayCard(
        color: primary ? ClayColors.primaryPurple : const Color(0xFFFFF1D1),
        borderRadius: primary ? 28 : 16,
        padding: EdgeInsets.zero,
        child: IconButton(
          tooltip: tooltip,
          onPressed: onPressed,
          icon:
              Icon(icon, color: primary ? Colors.white : ClayColors.deepPurple),
        ),
      );
}
