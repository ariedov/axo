import 'package:material_ui/material_ui.dart';

import '../data/game_catalog.dart';
import '../data/models.dart';
import '../screens/bonus_points_screen.dart';
import '../screens/badges_screen.dart';
import '../screens/games_screen.dart';
import '../screens/parent_settings_screen.dart';
import '../state/habit_scope.dart';
import '../strings.dart';
import '../theme.dart';
import '../widgets/axolotl_mascot.dart';
import '../widgets/badge_shelf.dart';
import '../widgets/completed_goals_sheet.dart';
import '../widgets/completion_bonus_dialog.dart';
import '../widgets/game_card.dart';
import '../widgets/game_plays_banner.dart';
import '../widgets/goal_tile.dart';
import '../widgets/good_things_card.dart';
import '../widgets/parent_gate.dart';
import '../widgets/parent_goals_sheet.dart';
import '../widgets/points_hero.dart';
import '../widgets/strikes_card.dart';
import '../widgets/task_calendar.dart';
import '../widgets/task_editor.dart';
import '../widgets/task_tile.dart';
import '../widgets/timer_run_overlay.dart';
import '../widgets/timer_setup_sheet.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  var _openedActiveTimer = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_openedActiveTimer) return;
    _openedActiveTimer = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (HabitScope.of(context).activeTimer != null) {
        showTimerRunDialog(context);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final store = HabitScope.of(context);
    final mood = store.axoMood;

    return Scaffold(
      floatingActionButton: store.timerEnabled && store.activeTimer == null
          ? FloatingActionButton.extended(
              key: const Key('timer-fab'),
              tooltip: S.timer,
              onPressed: () => _openTimer(context),
              backgroundColor: AppColors.pink,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.timer_rounded),
              label: Text(S.timer),
            )
          : null,
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [AppColors.peach, Color(0xFFFFE4EC), AppColors.peach],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: RefreshIndicator(
                key: const Key('home-refresh'),
                onRefresh: _refresh,
                color: AppColors.pink,
                backgroundColor: AppColors.card,
                child: CustomScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  slivers: [
                    SliverToBoxAdapter(
                      child: Column(
                        children: [
                          const SizedBox(height: 8),
                          Text(
                            S.appName,
                            style: Theme.of(context).textTheme.headlineMedium
                                ?.copyWith(fontWeight: FontWeight.w900),
                          ),
                          PointsHero(
                            points: store.totalPoints,
                            streak: store.streak,
                            onLabelTap: () => _openBonus(context),
                          ),
                          AxolotlMascot(mood: mood, size: 128),
                          SpeechBubble(
                            text: S.mascotLine(
                              remaining: store.pendingCount,
                              waiting: store.waitingCount,
                              verified: store.verifiedCount,
                              mood: mood,
                              streak: store.streak,
                            ),
                          ),
                          const GoodThingsCard(),
                          const SizedBox(height: 8),
                        ],
                      ),
                    ),
                    if (store.goals.isNotEmpty) ...[
                      SliverToBoxAdapter(child: _SectionTitle(title: S.goals)),
                      if (store.activeGoals.isNotEmpty)
                        SliverList.builder(
                          itemCount: store.activeGoals.length,
                          itemBuilder: (context, index) {
                            final goal = store.activeGoals[index];
                            return GoalTile(
                              goal: goal,
                              points: store.totalPoints,
                              onSpend: () => _spendGoal(context, goal),
                            );
                          },
                        ),
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                          child: Center(
                            child: TextButton.icon(
                              key: const Key('all-goals'),
                              onPressed: () => showAllGoalsSheet(context),
                              icon: const Icon(
                                Icons.emoji_events_rounded,
                                size: 18,
                              ),
                              label: Text(
                                S.showAllGoals,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                    SliverToBoxAdapter(
                      child: _SectionTitle(
                        title: S.todaysTasks,
                        subtitle: store.todayPossiblePoints == 0
                            ? null
                            : S.todayTaskPoints(
                                store.todayEarnedPoints,
                                store.todayPossiblePoints,
                              ),
                        onAdd: () => _addDailyTask(context),
                        addKey: const Key('add-daily-task'),
                      ),
                    ),
                    SliverList.builder(
                      itemCount: store.todayDailyTasks.length,
                      itemBuilder: (context, index) {
                        final task = store.todayDailyTasks[index];
                        return TaskTile(
                          task: task,
                          onSubmit: () => store.submit(task.id),
                          onUnsubmit: () => store.unsubmit(task.id),
                          onVerify: () => _verify(context, task),
                        );
                      },
                    ),
                    const SliverToBoxAdapter(child: GoodThingButton()),
                    if (store.waitingCount > 0)
                      const SliverToBoxAdapter(child: _ApproveCompleted()),
                    if (store.pendingCount == 0 && store.waitingCount == 0)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(24, 4, 24, 16),
                          child: Text(
                            S.allDone,
                            textAlign: TextAlign.center,
                            style: TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                      ),
                    SliverToBoxAdapter(
                      child: _SectionTitle(
                        title: S.optionalTasks,
                        subtitle: store.extraTasks.isEmpty
                            ? S.optionalTasksHint
                            : store.extraPossiblePoints == 0
                            ? null
                            : S.todayTaskPoints(
                                store.extraEarnedPoints,
                                store.extraPossiblePoints,
                              ),
                        onAdd: () => _addTodayTask(context),
                        addKey: const Key('add-today-task'),
                      ),
                    ),
                    SliverList.builder(
                      itemCount: store.extraTasks.length,
                      itemBuilder: (context, index) {
                        final task = store.extraTasks[index];
                        return TaskTile(
                          task: task,
                          onSubmit: () => store.submit(task.id),
                          onUnsubmit: () => store.unsubmit(task.id),
                          onVerify: () => _verify(context, task),
                        );
                      },
                    ),
                    SliverToBoxAdapter(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _SectionTitle(
                            title: S.miniGames,
                            onMore: () => Navigator.push<void>(
                              context,
                              MaterialPageRoute<void>(
                                builder: (_) => const GamesScreen(),
                              ),
                            ),
                            moreTooltip: S.allGames,
                            moreKey: const Key('all-games'),
                          ),
                          if (store.gameLimitEnabled)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
                              child: Text(
                                S.practiceOnly(
                                  store.rewardedPlays,
                                  store.playLimitMinutes,
                                ),
                                style: const TextStyle(
                                  color: AppColors.muted,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          if (store.gamesLocked)
                            const Padding(
                              padding: EdgeInsets.fromLTRB(24, 0, 24, 12),
                              child: GamePlaysBanner(compact: true),
                            ),
                          GameCardsRow(
                            games: pickRecentMiniGames(store.recentGameIds),
                          ),
                        ],
                      ),
                    ),
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 20),
                        child: _SectionTitle(
                          title: S.badges,
                          onMore: () => Navigator.push<void>(
                            context,
                            MaterialPageRoute<void>(
                              builder: (_) => const BadgesScreen(),
                            ),
                          ),
                          moreTooltip: S.allBadges,
                          moreKey: const Key('all-badges'),
                        ),
                      ),
                    ),
                    const SliverToBoxAdapter(child: BadgeShelf()),
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 20),
                        child: _SectionTitle(title: S.calendar),
                      ),
                    ),
                    const SliverToBoxAdapter(child: TaskCalendar()),
                    const SliverToBoxAdapter(
                      child: StrikesCard(key: Key('strikes-card')),
                    ),
                    const SliverToBoxAdapter(child: _ParentSection()),
                    SliverToBoxAdapter(
                      child: SizedBox(height: store.timerEnabled ? 88 : 28),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Pull-to-refresh: ask the parent's server for its answers and merge them.
  /// The merge is the same pass [HabitStore.syncNow] runs on start and on
  /// resume, and it never blocks the app; a refresh that does not work out
  /// stays silent, exactly like the one in parent settings.
  Future<void> _refresh() async {
    final store = HabitScope.of(context);
    if (!store.isLinked) {
      // Nothing to pull from: settle today instead so the gesture still means
      // something on a phone that is not paired.
      await store.ensureToday();
      return;
    }
    await store.syncNow();
  }

  Future<void> _openTimer(BuildContext context) async {
    final result = await showTimerSetupDialog(context);
    if (result == null || !context.mounted) return;
    await HabitScope.of(context)
        .startTimer(duration: result.duration, reason: result.reason);
    if (!context.mounted) return;
    await showTimerRunDialog(context);
  }

  Future<void> _openBonus(BuildContext context) async {
    if (!await askParent(context, message: S.bonusPointsPrompt)) return;
    if (!context.mounted) return;
    await Navigator.push<void>(
      context,
      MaterialPageRoute<void>(builder: (_) => const BonusPointsScreen()),
    );
  }

  Future<void> _addDailyTask(BuildContext context) async {
    if (!await askParent(context, message: S.addDailyTaskPrompt)) return;
    if (!context.mounted) return;
    final result = await editTaskDialog(context, oneOffDefault: true);
    final task = result?.task;
    if (task == null || !context.mounted) return;
    await HabitScope.of(context).upsertTask(task);
  }

  Future<void> _addTodayTask(BuildContext context) async {
    if (!await askParent(context, message: S.addTodayTaskPrompt)) return;
    if (!context.mounted) return;
    final result = await editTaskDialog(
      context,
      optional: true,
      oneOffDefault: true,
    );
    final task = result?.task;
    if (task == null || !context.mounted) return;
    await HabitScope.of(context).upsertTask(task);
  }

  Future<void> _spendGoal(BuildContext context, RewardGoal goal) async {
    final store = HabitScope.of(context);
    if (!goal.canAfford(store.totalPoints)) return;
    if (!await askParent(context, message: S.spendGoalPrompt)) return;
    if (!context.mounted) return;
    if (!await showSpendGoalDialog(context, goal)) return;
    if (!context.mounted) return;
    await store.spendGoal(goal.id);
  }

  Future<void> _verify(BuildContext context, HabitTask task) {
    return verifyTaskWithBonus(context, task);
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({
    required this.title,
    this.subtitle,
    this.onAdd,
    this.addKey,
    this.onMore,
    this.moreTooltip,
    this.moreKey,
  });

  final String title;
  final String? subtitle;
  final VoidCallback? onAdd;
  final Key? addKey;
  final VoidCallback? onMore;
  final String? moreTooltip;
  final Key? moreKey;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 12, 12, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.titleLarge
                      ?.copyWith(fontWeight: FontWeight.w900),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                      height: 1.2,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (onAdd != null)
            IconButton(
              key: addKey,
              tooltip: S.addTask,
              onPressed: onAdd,
              icon: const Icon(Icons.add_circle_rounded),
              color: AppColors.pinkDark,
            ),
          if (onMore != null)
            IconButton(
              key: moreKey,
              tooltip: moreTooltip,
              onPressed: onMore,
              icon: const Icon(Icons.chevron_right_rounded),
              color: AppColors.pinkDark,
            ),
        ],
      ),
    );
  }
}

class _ApproveCompleted extends StatelessWidget {
  const _ApproveCompleted();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
      child: Align(
        alignment: Alignment.center,
        child: TextButton(
          key: const Key('approve-completed'),
          onPressed: () => verifySubmittedDailyWithBonus(context),
          child: Text(
            S.approveCompleted,
            style: TextStyle(
              color: AppColors.muted,
              fontWeight: FontWeight.w700,
              fontSize: 13,
            ),
          ),
        ),
      ),
    );
  }
}

class _ParentSection extends StatelessWidget {
  const _ParentSection();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 28, 20, 0),
      child: TextButton(
        onPressed: () async {
          if (!await askParent(context, message: S.parentSectionPrompt)) {
            return;
          }
          if (!context.mounted) return;
          await Navigator.push<void>(
            context,
            MaterialPageRoute<void>(
              builder: (_) => const ParentSettingsScreen(),
            ),
          );
        },
        child: Text(
          S.parentSection,
          style: TextStyle(
            color: AppColors.muted,
            fontWeight: FontWeight.w700,
            fontSize: 13,
          ),
        ),
      ),
    );
  }
}
