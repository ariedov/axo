import 'data/app_language.dart';
import 'models.dart';

/// UI copy for the parent app.
///
/// Ukrainian unless the parent picks English; call sites keep using `S.foo`.
class S {
  static AppLanguage language = AppLanguage.uk;

  static bool get isEnglish => language == AppLanguage.en;

  static String _t(String uk, String en) => isEnglish ? en : uk;

  // Language names stay in their own language so a parent can find them.
  static String get languageShort => _t('УКР', 'ENG');

  // Login.
  static String get appTitle => _t('Axo для батьків', 'Axo for parents');
  static String get loginTagline => _t(
    'Бачте день дитини й радійте разом із нею.',
    'See your child’s day and cheer them on.',
  );
  static String get email => _t('Ел. пошта', 'Email');
  static String get password => _t('Пароль', 'Password');
  static String get signIn => _t('Увійти', 'Sign in');
  static String get emailRequired =>
      _t('Вкажіть електронну пошту.', 'Enter your email.');
  static String get emailInvalid => _t(
    'Це не схоже на електронну пошту.',
    'That does not look like an email.',
  );
  static String get passwordRequired =>
      _t('Вкажіть пароль.', 'Enter your password.');
  static String signInFailed(Object error) =>
      _t('Не вдалося увійти: $error', 'Could not sign in: $error');

  // Children.
  static String get myChildren => _t('Мої діти', 'My children');
  static String get signOut => _t('Вийти', 'Sign out');
  static String get signOutQuestion => _t('Вийти з акаунта?', 'Sign out?');
  static String get signOutBody => _t(
    'Щоб увійти знову, знадобиться пароль.',
    'You will need your password to sign in again.',
  );
  static String get stay => _t('Залишитися', 'Stay');
  static String get linkChild => _t('Прив’язати дитину', 'Link a child');
  static String get tryAgain => _t('Спробувати ще', 'Try again');
  static String get noChildrenYet =>
      _t('Ще немає прив’язаних дітей', 'No children linked yet');
  static String get noChildrenHint => _t(
    'Відкрийте Axo на пристрої дитини і відскануйте код, який ми покажемо тут.',
    'Open Axo on your child’s device and scan the code we show here.',
  );
  static String get childLinked => _t('Дитину прив’язано!', 'Child linked!');
  static String get noFamilyYet => _t(
    'Цей акаунт ще не в жодній родині.',
    'This account is not in a family yet.',
  );
  static String get noFamilyHint => _t(
    'Попросіть адміністратора додати вас до родини — тоді тут з’являться діти.',
    'Ask an administrator to add you to a family and the children will show up here.',
  );
  static String loadChildrenFailed(Object error) => _t(
    'Не вдалося завантажити дітей: $error',
    'Could not load your children: $error',
  );
  static String get noDayYet => _t('Ще немає дня', 'No day yet');
  static String todayProgress(int completed, int total) =>
      _t('Сьогодні $completed/$total', 'Today $completed/$total');
  static String lastUpload(String when) =>
      _t('Останнє завантаження $when', 'Last upload $when');

  static String platformLabel(String platform) => switch (platform) {
    'android' => 'Android',
    'ios' => 'iOS',
    'web' => _t('Веб', 'Web'),
    _ => _t('Інше', 'Other'),
  };

  // Link flow.
  static String get linkTitle => _t('Прив’язати дитину', 'Link a child');
  static String get linkHint => _t(
    'Відкрийте Axo на пристрої дитини, натисніть «Прив’язати з батьком» і відскануйте цей код.',
    'Open Axo on your child’s device, tap “Link with a parent” and scan this code.',
  );
  static String get cancel => _t('Скасувати', 'Cancel');
  static String get codeExpired => _t(
    'Код прострочено, згенеруйте новий.',
    'This code expired, generate a new code.',
  );
  static String get generateNewCode =>
      _t('Згенерувати новий код', 'Generate a new code');
  static String get orTypeCode =>
      _t('або введіть цей код в Axo', 'or type this code in Axo');
  static String get waitingForChild =>
      _t('Чекаємо на пристрій дитини…', 'Waiting for the child device…');
  static String createLinkFailed(Object error) => _t(
    'Не вдалося створити код: $error',
    'Could not create a link code: $error',
  );

  // One child's day.
  static String get mandatory => _t('Обов’язкові', 'Mandatory');
  static String get optional => _t('Додаткові', 'Optional');
  static String get nothingMandatory =>
      _t('Сьогодні немає обов’язкових завдань.', 'Nothing mandatory today.');
  static String get noOptionalTasks =>
      _t('Сьогодні немає додаткових завдань.', 'No optional tasks today.');
  static String get history => _t('Історія', 'History');
  static String get todayWord => _t('Сьогодні', 'Today');

  /// `23 вересня: 6/13` for a past day's header pill.
  static String dayProgress(String day, int completed, int total) =>
      '${dayTitle(day)}: $completed/$total';
  static String get pickDay => _t('Обрати інший день', 'Pick another day');
  static String get noTasksThatDay =>
      _t('Цього дня завдань немає.', 'No tasks on this day.');

  /// `23 вересня 2026` for a `YYYY-MM-DD` day key.
  static String dayTitle(String day) {
    final parts = day.split('-');
    if (parts.length != 3) return day;
    final year = int.tryParse(parts[0]);
    final month = int.tryParse(parts[1]);
    final number = int.tryParse(parts[2]);
    if (year == null || month == null || number == null) return day;
    return '$number ${monthName(month)} $year';
  }

  static String get addTask => _t('Додати завдання', 'Add a task');
  static String get renameChild =>
      _t('Перейменувати дитину', 'Rename this child');
  static String get renameChildBody => _t(
    'Так дитина називатиметься в цьому застосунку.',
    'This is the name shown for this child in the app.',
  );
  static String get childName => _t('Ім’я', 'Name');
  static String get nameRequired => _t('Введіть ім’я.', 'Enter a name.');
  static String get nameTooLong => _t(
    'Ім’я задовге — до 60 символів.',
    'That name is too long — 60 characters at most.',
  );
  static String renamed(String name) =>
      _t('Тепер це «$name».', 'Renamed to $name.');
  static String renameFailed(Object error) => _t(
    'Не вдалося перейменувати: $error',
    'Could not rename the child: $error',
  );
  static String get childMenu => _t('Більше', 'More');
  static String get unlinkChild => _t('Від’єднати дитину', 'Unlink this child');
  static String get unlinkChildTitle =>
      _t('Від’єднати дитину?', 'Unlink this child?');
  static String unlinkChildBody(String name) => _t(
    '«$name» більше не надсилатиме дані, і нові дні тут не з’являтимуться. '
        'Уся вже збережена історія залишиться. Щоб підключити телефон знову, '
        'знадобиться новий код із застосунку дитини.',
    '$name will stop sending data and new days will not show up here. '
        'Everything already stored stays. Connecting the phone again needs a '
        'new code from the child\'s app.',
  );
  static String get unlinkChildConfirm => _t('Від’єднати', 'Unlink');
  static String childUnlinked(String name) =>
      _t('«$name» від’єднано.', '$name is unlinked.');
  static String unlinkFailed(Object error) =>
      _t('Не вдалося від’єднати: $error', 'Could not unlink the child: $error');
  static String get unlinkedBadge => _t('Від’єднано', 'Unlinked');
  static String get markVerified => _t('Позначити виконаним', 'Mark verified');
  static String get markReady => _t('Позначити готовим', 'Mark ready');
  static String get editTask => _t('Редагувати завдання', 'Edit task');
  static String statusChanged(String title, TaskStatus status) =>
      '$title: ${statusLabel(status).toLowerCase()}';
  static String updateFailed(String title, Object error) => _t(
    'Не вдалося оновити «$title»: $error',
    'Could not update $title: $error',
  );
  static String loadChildFailed(String name, Object error) => _t(
    'Не вдалося завантажити $name: $error',
    'Could not load $name: $error',
  );

  static String get statusPending => _t('Очікує', 'Pending');
  static String get statusReady => _t('Готово', 'Ready');
  static String get statusVerified => _t('Перевірено', 'Verified');

  static String statusLabel(TaskStatus status) => switch (status) {
    TaskStatus.pending => statusPending,
    TaskStatus.submitted => statusReady,
    TaskStatus.verified => statusVerified,
  };

  /// `4 бали · Перевірено`.
  static String pointsLine(int points, TaskStatus status) =>
      '${pointsLong(points)} · ${statusLabel(status)}';

  /// Plural-aware Ukrainian: 1 бал, 3 бали, 5 балів.
  static String pointsLong(int points) {
    if (isEnglish) return '$points points';
    final rest = points % 100;
    if (rest >= 11 && rest <= 14) return '$points балів';
    return switch (points % 10) {
      1 => '$points бал',
      2 || 3 || 4 => '$points бали',
      _ => '$points балів',
    };
  }

  /// Short pill text: `42 б.` / `42 pts`.
  static String pointsShort(int points) =>
      isEnglish ? '$points pts' : '$points б.';

  static String doneOfTotal(int completed, int total) =>
      isEnglish ? '$completed/$total done' : '$completed/$total виконано';

  static String get noFinishedDays => _t(
    'Ще немає завершених днів — вони з’являться після наступного завантаження.',
    'No finished days yet — they show up after the next upload.',
  );

  // Games, good things and the focus timer.
  static String get gamesToday => _t('Ігри сьогодні', 'Games today');
  static String get noGamesToday =>
      _t('Сьогодні ще не гралися.', 'No games played today yet.');
  static String gameRounds(int rounds) {
    if (isEnglish) return rounds == 1 ? '1 round' : '$rounds rounds';
    final rest = rounds % 100;
    if (rest >= 11 && rest <= 14) return '$rounds раундів';
    return switch (rounds % 10) {
      1 => '$rounds раунд',
      2 || 3 || 4 => '$rounds раунди',
      _ => '$rounds раундів',
    };
  }

  /// `Пам’ять ×2, Ділення ×1` — the day's games, most played first.
  static String gameTally(List<String> labels, List<int> counts) {
    final parts = <String>[
      for (var index = 0; index < labels.length; index++)
        '${labels[index]} ×${counts[index]}',
    ];
    return parts.join(', ');
  }

  /// A readable name for a kid-app game id.
  static String gameName(String gameId) {
    final id = gameId.trim();
    if (id.isEmpty) return _t('Гра', 'Game');
    return switch (id) {
      'times_tables' => _t('Таблиця множення', 'Times tables'),
      'spelling' => _t('Правопис', 'Spelling'),
      'english' => _t('Англійська', 'English'),
      'division' => _t('Ділення', 'Division'),
      'memory' => _t('Пам’ять', 'Memory'),
      'simon' => _t('Послідовність', 'Simon'),
      _ => id[0].toUpperCase() + id.substring(1).replaceAll('_', ' '),
    };
  }

  static String get goodThings => _t('Хороші речі', 'Good things');
  static String get noGoodThings => _t(
    'Дитина ще не додала хороших речей.',
    'Your child has not noted anything good yet.',
  );

  static String get focusToday => _t('Фокус сьогодні', 'Focus today');
  static String get noFocusToday =>
      _t('Сьогодні таймера ще не було.', 'No timer sessions today yet.');
  static String focusLine(int sessions, int minutes) {
    final length = isEnglish
        ? (minutes == 1 ? '1 min' : '$minutes min')
        : '$minutes хв';
    final count = isEnglish
        ? (sessions == 1 ? '1 session' : '$sessions sessions')
        : sessions == 1
        ? '$sessions сесія'
        : (sessions % 10 >= 2 &&
              sessions % 10 <= 4 &&
              (sessions % 100 < 12 || sessions % 100 > 14))
        ? '$sessions сесії'
        : '$sessions сесій';
    return '$count · $length';
  }

  static String get focusRunning => _t('іде зараз', 'running now');
  static String get activity => _t('Активність', 'Activity');

  // Goals.
  static String get goals => _t('Цілі', 'Goals');
  static String get goalsHint => _t(
    'Створюйте цілі, до яких дитина збирає бали.',
    'Create goals for your child to save points for.',
  );
  static String get addGoal => _t('Додати ціль', 'Add a goal');
  static String get editGoal => _t('Редагувати ціль', 'Edit goal');
  static String get newGoal => _t('Нова ціль', 'New goal');
  static String get goalTitle => _t('Назва', 'Title');
  static String get goalTitleRequired =>
      _t('Дайте цілі назву.', 'Give the goal a name.');
  static String get goalCost => _t('Вартість у балах', 'Cost in points');
  static String get goalCostRange =>
      _t('Від 1 до 10000 балів.', 'Between 1 and 10000 points.');
  static String goalCostLine(int cost) => pointsLong(cost);
  static String goalProgress(int points, int cost) => '$points / $cost';
  static String get goalRedeemed => _t('Отримано', 'Redeemed');
  static String get markGoalRedeemed =>
      _t('Позначити отриманою', 'Mark as redeemed');
  static String get redeemGoalQuestion =>
      _t('Позначити ціль отриманою?', 'Mark this goal as redeemed?');
  static String redeemGoalBody(String title) => _t(
    '«$title» позначиться як отримана на телефоні дитини після синхронізації. Бали дитини не зміняться — скористайтеся карткою балів, якщо потрібно їх зняти.',
    '“$title” will be marked as redeemed on your child’s phone at the next sync. Your child’s points stay the same — use the points card if you need to take points away.',
  );
  static String goalMarkedRedeemed(String title) => _t(
    'Ціль «$title» позначено отриманою.',
    'Goal “$title” marked as redeemed.',
  );
  static String redeemGoalFailed(Object error) => _t(
    'Не вдалося позначити ціль отриманою: $error',
    'Could not mark the goal as redeemed: $error',
  );
  static String get noGoalsYet => _t(
    'Ще немає цілей — додайте першу.',
    'No goals yet — add the first one.',
  );
  static String get noActiveGoals => _t(
    'Немає активних цілей — додайте нову.',
    'No active goals — add a new one.',
  );
  static String get showAllGoals => _t('Показати всі цілі', 'Show all goals');
  static String get showActiveGoals =>
      _t('Показати активні цілі', 'Show active goals');
  static String get deleteGoalTitle =>
      _t('Прибрати ціль?', 'Remove this goal?');
  static String deleteGoalBody(String title) => _t(
    '«$title» зникне зі списку дитини, але залишиться в історії.',
    '“$title” disappears from your child’s list but stays in history.',
  );
  static String get deleteGoal => _t('Прибрати', 'Remove');
  static String goalSaved(String title) => _t(
    'Ціль «$title» збережено — чекає на телефоні дитини.',
    'Goal “$title” saved — waiting for your child’s phone.',
  );
  static String goalArchived(String title) =>
      _t('Ціль «$title» прибрано.', 'Goal “$title” removed.');
  static String saveGoalFailed(Object error) =>
      _t('Не вдалося зберегти ціль: $error', 'Could not save the goal: $error');

  // Points awarded or retracted from the parent app.
  static String get points => _t('Бали', 'Points');
  static String get pointsHint => _t(
    'Нарахуйте бали або зніміть їх за щось конкретне.',
    'Award points or take them away for something specific.',
  );
  static String get awardPoints => _t('Нарахувати бали', 'Award points');
  static String get retractPoints => _t('Зняти бали', 'Take points away');
  static String get pointsAwardTitle => _t('Нарахувати бали', 'Award points');
  static String get pointsRetractTitle => _t('Зняти бали', 'Take points away');
  static String get pointsAmountLabel => _t('Скільки балів', 'How many points');
  static String get pointsReasonLabel => _t('За що', 'What for');
  static String get pointsReasonHint =>
      _t('Наприклад: прибрав кімнату', 'For example: tidied the room');
  static String get pointsAmountInvalid => _t(
    'Вкажіть ціле число від 1 до 1000.',
    'Enter a whole number from 1 to 1000.',
  );
  static String get pointsReasonRequired =>
      _t('Напишіть, за що бали.', 'Say what the points are for.');
  static String get pointsAwardQueued => _t(
    'Бали нараховано — чекає на телефоні дитини.',
    'Points awarded — waiting for your child’s phone.',
  );
  static String get pointsRetractQueued => _t(
    'Бали знято — чекає на телефоні дитини.',
    'Points taken away — waiting for your child’s phone.',
  );
  static String get pointsPending => _t('чекає', 'pending');
  static String get pointsApplied => _t('застосовано', 'applied');
  static String get recentPointChanges =>
      _t('Останні зміни балів', 'Recent point changes');
  static String pointCommandLine(
    int delta,
    String title,
    DateTime? at,
    bool pending, {
    String? by,
  }) {
    final amount = '${delta > 0 ? '+' : '-'}${pointsLong(delta.abs())}';
    final parts = <String>[amount];
    if (title.trim().isNotEmpty) parts.add(title.trim());
    if (at != null) parts.add(uploadLabel(at));
    final who = by?.trim() ?? '';
    if (who.isNotEmpty) parts.add(who);
    parts.add(pending ? pointsPending : pointsApplied);
    return parts.join(' · ');
  }

  static String pointsFailed(Object error) => _t(
    'Не вдалося змінити бали: $error',
    'Could not change the points: $error',
  );

  // Strikes.
  static String get strikes => _t('Страйки', 'Strikes');

  /// Plural-aware Ukrainian: 1 страйк, 3 страйки, 5 страйків.
  static String strikesLong(int count) {
    if (isEnglish) return count == 1 ? '1 strike' : '$count strikes';
    final rest = count % 100;
    if (rest >= 11 && rest <= 14) return '$count страйків';
    return switch (count % 10) {
      1 => '$count страйк',
      2 || 3 || 4 => '$count страйки',
      _ => '$count страйків',
    };
  }

  static String strikesCounter(int count, int threshold) => '$count/$threshold';

  static String get noStrikes => _t('Страйків немає', 'No strikes');

  /// `12 грудня` / `12 Dec` — a day without the time.
  static String dayLabel(DateTime day) => '${day.day} ${monthName(day.month)}';

  static String strikeDayLabel(DateTime day) =>
      _t('Останній страйк: ${dayLabel(day)}', 'Last strike: ${dayLabel(day)}');

  /// What a run of strikes costs, as the phone has it configured.
  static String penaltyLine(int points, int threshold) => _t(
    '${strikesLong(threshold)} — мінус ${pointsLong(points)}',
    '${strikesLong(threshold)} cost ${pointsLong(points)}',
  );

  static String get addStrike => _t('Додати страйк', 'Add a strike');
  static String get clearStrikes => _t('Скасувати страйки', 'Clear strikes');
  static String get addStrikeQuestion => _t('Додати страйк?', 'Add a strike?');
  static String get addStrikeBody => _t(
    'Дитина побачить його на телефоні після наступної синхронізації.',
    'Your child sees it on their phone at the next sync.',
  );
  static String get clearStrikesQuestion =>
      _t('Скасувати всі страйки?', 'Clear all strikes?');
  static String get clearStrikesBody => _t(
    'Страйки зникнуть на телефоні дитини після наступної синхронізації.',
    'They disappear from your child’s phone at the next sync.',
  );
  static String get strikeQueued => _t(
    'Страйк додано — чекає на телефоні дитини.',
    'Strike added — waiting for your child’s phone.',
  );
  static String get strikesCleared => _t(
    'Страйки скасовано — чекає на телефоні дитини.',
    'Strikes cleared — waiting for your child’s phone.',
  );
  static String get strikePending => _t('чекає', 'pending');
  static String get strikeApplied => _t('застосовано', 'applied');

  static String strikeCommandLabel(StrikeAction action) => switch (action) {
    StrikeAction.add => _t('Додано страйк', 'Strike added'),
    StrikeAction.clear => _t('Страйки скасовано', 'Strikes cleared'),
  };

  /// `Додано страйк · 12 груд, 18:20 · тато · чекає`.
  ///
  /// [by] is the parent account the server recorded, so two parents can see
  /// whose strike they are looking at.
  static String strikeCommandLine(
    StrikeAction action,
    DateTime? at,
    bool pending, {
    String? by,
  }) {
    final parts = <String>[strikeCommandLabel(action)];
    if (at != null) parts.add(uploadLabel(at));
    final who = by?.trim() ?? '';
    if (who.isNotEmpty) parts.add(who);
    parts.add(pending ? strikePending : strikeApplied);
    return parts.join(' · ');
  }

  static String get recentStrikes => _t('Останні дії', 'Recent actions');

  static String strikeFailed(Object error) => _t(
    'Не вдалося передати страйк: $error',
    'Could not send the strike: $error',
  );

  static String moodLabel(int? bond) {
    if (bond == null) return _t('Невідомо', 'Unknown');
    if (bond >= 80) return _t('Радісний', 'Joyful');
    if (bond >= 50) return _t('Щасливий', 'Happy');
    if (bond >= 25) return _t('Задоволений', 'Content');
    return _t('Сором’язливий', 'Shy');
  }

  static String moodLine(int? bond) => isEnglish
      ? 'Axo is ${moodLabel(bond).toLowerCase()}'
      : 'Настрій Axo: ${moodLabel(bond).toLowerCase()}';

  static String bond(int percent) => _t('Зв’язок $percent%', 'Bond $percent%');

  // Task editor.
  static String get editTaskTitle => _t('Редагувати завдання', 'Edit task');
  static String get newTaskTitle => _t('Нове завдання', 'New task');
  static String get archive => _t('Архівувати', 'Archive');
  static String get archiveQuestion =>
      _t('Архівувати це завдання?', 'Archive this task?');
  static String archiveBody(String title) => _t(
    '«$title» зникне зі списку дитини, але залишиться в історії. Ви зможете додати його знову пізніше.',
    '“$title” disappears from the child’s list but stays in their history. You can add it again later.',
  );
  static String get keep => _t('Залишити', 'Keep');
  static String get titleLabel => _t('Назва', 'Title');
  static String get titleRequired =>
      _t('Дайте завданню назву.', 'Give the task a name.');
  static String get pointsLabel => _t('Бали', 'Points');
  static String get wholeNumber =>
      _t('Використайте ціле число.', 'Use a whole number.');
  static String get pointsRange =>
      _t('Від 0 до 100 балів.', 'Between 0 and 100 points.');
  static String get iconLabel => _t('Іконка', 'Icon');
  static String get optionalTask => _t('Додаткове завдання', 'Optional task');
  static String get optionalHint => _t(
    'Додаткові завдання дають бонусні бали, а не штрафи.',
    'Optional tasks give bonus points, not strikes.',
  );
  static String get daysLabel => _t('Дні', 'Days');
  static String get daysHint => _t(
    'Якщо нічого не вибрано — щодня.',
    'Nothing selected means every day.',
  );
  static String oneOffOn(String label) =>
      _t('Разове завдання на $label', 'A one-off task for $label');
  static String get save => _t('Зберегти', 'Save');
  static String get saveChanges => _t('Зберегти зміни', 'Save changes');
  static String get addTaskSave => _t('Додати завдання', 'Add task');
  static String saveTaskFailed(Object error) => _t(
    'Не вдалося зберегти завдання: $error',
    'Could not save the task: $error',
  );
  static String archiveTaskFailed(Object error) => _t(
    'Не вдалося архівувати завдання: $error',
    'Could not archive the task: $error',
  );

  static String weekdayShort(int weekday) {
    const uk = ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Нд'];
    const en = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    if (weekday < 1 || weekday > 7) return '';
    return isEnglish ? en[weekday - 1] : uk[weekday - 1];
  }

  /// Ukrainian months in the genitive, matching the kid app.
  static String monthName(int month) {
    const uk = [
      'січня',
      'лютого',
      'березня',
      'квітня',
      'травня',
      'червня',
      'липня',
      'серпня',
      'вересня',
      'жовтня',
      'листопада',
      'грудня',
    ];
    const en = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    if (month < 1 || month > 12) return '';
    return isEnglish ? en[month - 1] : uk[month - 1];
  }

  static String get noUploadYet =>
      _t('Ще не було завантажень', 'No upload yet');

  /// `12 груд, 08:05` / `12 Dec, 08:05`.
  static String uploadLabel(DateTime? at) {
    if (at == null) return noUploadYet;
    final hour = at.hour.toString().padLeft(2, '0');
    final minute = at.minute.toString().padLeft(2, '0');
    return '${at.day} ${monthName(at.month)}, $hour:$minute';
  }

  /// `Пн 8` / `Mon 8`.
  static String shortDayLabel(DateTime day) =>
      '${weekdayShort(day.weekday)} ${day.day}';

  /// Server failures arrive as English text; the parent sees them translated.
  static String apiError(Object error) {
    final raw = error is Exception ? error.toString() : '$error';
    if (isEnglish) return raw;
    const exact = {
      'Wrong email or password.': 'Невірна пошта або пароль.',
      'Your session expired. Sign in again.':
          'Сесія завершилася. Увійдіть знову.',
      'Not found on the Axo server.': 'Не знайдено на сервері Axo.',
    };
    final translated = exact[raw];
    if (translated != null) return translated;
    if (raw.startsWith('Axo server: ')) {
      return 'Сервер Axo: ${raw.substring('Axo server: '.length)}';
    }
    if (raw.startsWith('Axo server error (')) {
      return 'Помилка сервера Axo (${raw.substring('Axo server error ('.length)}';
    }
    if (raw.startsWith('Could not reach the Axo server')) {
      return 'Не вдалося зв’язатися із сервером Axo'
          '${raw.substring('Could not reach the Axo server'.length)}';
    }
    return raw;
  }
}
