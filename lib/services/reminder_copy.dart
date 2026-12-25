import '../models/app_models.dart';

/// User-facing copy for every reminder the scheduler can fire.
///
/// Pure and plugin-free, so the wording is testable and the Android channels
/// and the Windows toasts read the same strings instead of drifting apart.

const List<({String title, String body})> _morningMessages = [
  (
    title: 'صباح النشاط! ☀️ بدأت يومك بإيه؟',
    body: 'سجّل أول إنجاز في 5 ثواني وخلّي ساعو فرحان بيك.',
  ),
  (
    title: 'ساعو بيصبّح عليك ☕ عملت إيه الساعة دي؟',
    body: 'رد من الإشعار مباشرة بدون ما تفتح التطبيق!',
  ),
  (
    title: 'بداية قوية ليومك 🚀 إيه أول خطوة خلصتها؟',
    body: 'توثيق أول ساعات الصبح بيضاعف التزامك باقي اليوم.',
  ),
  (
    title: 'ساعة عدّت من الصبح ⏱ طمنّي على إنجازك',
    body: 'حتى لو خطوة صغيرة.. سجّلها دلوقتي في ساعتي.',
  ),
];

const List<({String title, String body})> _middayMessages = [
  (
    title: 'نص اليوم جيه! ⚡ أنجزت إيه في الساعة اللي فاتت؟',
    body: 'اضغط "سجّل بسرعة" واكتب سطر واحد بس.',
  ),
  (
    title: 'ساعو بيطمن عليك 👀 ماشي على الخطة؟',
    body: 'وقفة 5 ثواني تسجّل فيها وقتك وتكمل بتركيز.',
  ),
  (
    title: 'استراحة سريعة مع ساعو 🍅 خلصت إيه دلوقتي؟',
    body: 'كل ساعة بتسجلها بتقرّبك من هدفك خطوة.',
  ),
  (
    title: 'إيه الأخبار يا بطل؟ 💪 سجّل الساعة اللي فاتت',
    body: 'رد من الإشعار مباشرة وهيتحفظ تلقائياً في يومياتك.',
  ),
];

const List<({String title, String body})> _afternoonMessages = [
  (
    title: 'لسه في وقت تبدع! 🔥 عملت إيه آخر ساعة؟',
    body: 'سلسلتك مستمرة بيك.. اكتب إنجازك في ثانية.',
  ),
  (
    title: 'ساعو ماسك الساعة ⏰ فين إنجاز الفترة دي؟',
    body: 'سواء شغل أو مذاكرة أو راحة — سجّلها عشان يومك يكتمل.',
  ),
  (
    title: 'كمّل بنفس الحماس 🎯 إيه اللي أنجزته دلوقتي؟',
    body: 'اسحب الإشعار واضغط "سجّل بسرعة" بدون ما تسيب شغلك.',
  ),
  (
    title: 'ساعة كمان عدّت! ✨ خلّي يومك متوثّق صح',
    body: 'ساعو بيحسبلك نقاط XP مع كل ساعة بتسجلها.',
  ),
];

const List<({String title, String body})> _eveningMessages = [
  (
    title: 'مساء الإنجاز 🌙 قفّلت إيه في الساعة اللي فاتت؟',
    body: 'سجّل آخر خطواتك عشان ملخص اليوم يطلع مظبوط.',
  ),
  (
    title: 'قبل ما اليوم يخلص ✨ ساعو مستني تحديثك!',
    body: 'سطر واحد يحفظ مجهودك ويحمي سلسلتك اليومية 🔥',
  ),
  (
    title: 'ختامها مسك 🏆 أنجزت إيه الفترة دي؟',
    body: 'رد مباشرة من الإشعار وكمّل يومك براحتك.',
  ),
  (
    title: 'ساعو بيسألك آخر سؤال 📝 عملت إيه دلوقتي؟',
    body: 'كل دقيقة بتفرق.. وثّق ساعتك في ثانيتين.',
  ),
];

/// Hourly check-in copy for the slot that starts at [hour].
///
/// The pool follows the time of day and the pick varies by weekday, so the same
/// slot does not read the same two days running.
({String title, String body}) pickReminderMessage({
  required int hour,
  required int weekday,
  required int interval,
  required ReminderMode mode,
}) {
  final List<({String title, String body})> pool;
  if (hour >= 5 && hour < 12) {
    pool = _morningMessages;
  } else if (hour >= 12 && hour < 17) {
    pool = _middayMessages;
  } else if (hour >= 17 && hour < 21) {
    pool = _afternoonMessages;
  } else {
    pool = _eveningMessages;
  }
  final picked = pool[(hour + weekday * 3) % pool.length];
  final prefix = mode == ReminderMode.alarm ? '⏰ ' : '📝 ';
  if (interval > 1) {
    final span = interval == 2 ? 'ساعتين' : '$interval ساعات';
    return (
      title: '$prefix${picked.title}',
      body: 'مرّت $span — ${picked.body}',
    );
  }
  return (title: '$prefix${picked.title}', body: picked.body);
}

/// The 9:00 PM streak-risk copy for a streak of [streakDays] days.
({String title, String body}) streakRiskMessage(int streakDays) => (
      title: '🔥 سلسلتك ($streakDays أيام) في خطر!',
      body: 'ساعو قلقان عليك! سجّل ساعة واحدة قبل منتصف الليل للحفاظ على سلسلتك.',
    );

/// The copy for a goal whose deadline is today ([daysLeft] == 0) or coming up.
///
/// The body always says how much is left in hours and how far the goal got, so
/// the reminder is actionable without opening the app: a deadline the user has
/// to go and look up is a date, not a commitment (#99).
({String title, String body}) goalDeadlineMessage({
  required String goalTitle,
  required int percentDone,
  required int hoursLeft,
  int daysLeft = 0,
}) {
  final percent = percentDone.clamp(0, 100);
  final hours = hoursLeft <= 0 ? 'أقل من ساعة' : '$hoursLeft ساعة';
  if (daysLeft <= 0) {
    return (
      title: '⏳ النهاردة آخر يوم في «$goalTitle»',
      body: 'خلصت $percent% وفاضل $hours. اقفل الهدف قبل ما اليوم يخلص.',
    );
  }
  final left = daysLeft == 1 ? 'باقي يوم واحد' : 'باقي $daysLeft أيام';
  return (
    title: '📅 $left على «$goalTitle»',
    body: 'خلصت $percent% وفاضل $hours على الموعد النهائي.',
  );
}
