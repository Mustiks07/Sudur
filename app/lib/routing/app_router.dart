import 'dart:async';

import 'package:contracts/contracts.dart';
import 'package:go_router/go_router.dart';
import 'package:lessons/lessons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:sudur/config/app_config.dart';
import 'package:sudur/config/e01_config.dart';
import 'package:sudur/data/models/user_models.dart';
import 'package:sudur/data/repositories/app_user_repository.dart';
import 'package:sudur/data/repositories/course_repository.dart';
import 'package:sudur/data/repositories/exercise_repository.dart';
import 'package:sudur/data/repositories/reading_repository.dart';
import 'package:sudur/data/services/device_service.dart';
import 'package:sudur/data/services/prototype_session.dart';
import 'package:sudur/ui/course/view_models/course_view_models.dart';
import 'package:sudur/ui/course/view_models/skill_review_view_model.dart';
import 'package:sudur/ui/course/views/course_screens.dart';
import 'package:sudur/ui/course/views/skill_review_screen.dart';
import 'package:sudur/ui/exercise/view_models/exercise_view_model.dart';
import 'package:sudur/ui/exercise/views/exercise_screen.dart';
import 'package:sudur/ui/learn/view_models/learn_view_model.dart';
import 'package:sudur/ui/learn/views/learn_screen.dart';
import 'package:sudur/ui/more/view_models/report_view_model.dart';
import 'package:sudur/ui/more/views/report_screen.dart';
import 'package:sudur/ui/progress/views/progress_screens.dart';
import 'package:sudur/ui/read/view_models/read_view_model.dart';
import 'package:sudur/ui/read/views/read_screen.dart';
import 'package:sudur/ui/reading/views/reading_screen.dart';
import 'package:sudur/ui/self_check/view_models/self_check_view_model.dart';
import 'package:sudur/ui/self_check/views/self_check_screen.dart';
import 'package:sudur/ui/start/views/root_screen.dart';
import 'package:sudur/ui/today/views/step_coming_soon_screen.dart';

/// Creates a router owned by the application's dependency scope.
GoRouter createAppRouter(AppConfig config) => GoRouter(
  initialLocation: '/',
  routes: [
    GoRoute(path: '/', builder: (context, state) => const RootScreen()),
    GoRoute(
      path: '/prototype',
      builder: (context, state) {
        final query = state.uri.queryParameters;
        return ReadingScreen(
          from: _wordKey(query['from']),
          to: _wordKey(query['to']),
          stepId: query['step'],
        );
      },
    ),
    GoRoute(
      path: '/read',
      // Release mode Г (13.2, review N48.1): review goes straight to
      // self-check before any text is shown — from «Сегодня», «Повторить
      // сейчас» and exercises alike. Reading with visible support stays
      // for an explicit choice (`mode=supported`) and gives no rating.
      redirect: (context, state) =>
          readRedirect(context.read<AppUserRepository>(), state.uri),
      builder: (context, state) {
        final query = state.uri.queryParameters;
        final from = _wordKey(query['from']);
        final to = _wordKey(query['to']);
        if (from == null || to == null || to.compareTo(from) < 0) {
          return const StepComingSoonScreen();
        }
        return ChangeNotifierProvider<ReadViewModel>(
          create: (context) {
            final viewModel = ReadViewModel(
              reading: context.read<ReadingRepository>(),
              user: context.read<AppUserRepository>(),
              sessionFactory: context.read<PrototypeReadingSessionFactory>(),
              device: context.read<DeviceService>(),
              config: context.read<E01Config>(),
            );
            unawaited(
              viewModel.open(
                from: from,
                to: to,
                stepId: query['step'],
                mode: ReadMode.values
                    .where((m) => m.name == query['mode'])
                    .firstOrNull,
              ),
            );
            return viewModel;
          },
          child: const ReadScreen(),
        );
      },
    ),
    GoRoute(
      path: '/self',
      builder: (context, state) {
        final query = state.uri.queryParameters;
        final from = _wordKey(query['from']);
        final to = _wordKey(query['to']);
        if (from == null || to == null || to.compareTo(from) < 0) {
          return const StepComingSoonScreen();
        }
        return ChangeNotifierProvider<SelfCheckViewModel>(
          create: (context) {
            final viewModel = SelfCheckViewModel(
              reading: context.read<ReadingRepository>(),
              user: context.read<AppUserRepository>(),
            );
            unawaited(
              viewModel.open(from: from, to: to, stepId: query['step']),
            );
            return viewModel;
          },
          child: const SelfCheckScreen(),
        );
      },
    ),
    GoRoute(
      path: '/exercise',
      builder: (context, state) {
        final extra = state.extra;
        if (extra is! (CheckEvent, String?)) {
          return const StepComingSoonScreen();
        }
        return ChangeNotifierProvider<ExerciseViewModel>(
          create: (context) {
            final viewModel = ExerciseViewModel(
              context.read<ExerciseRepository>(),
            );
            unawaited(viewModel.open(extra.$1, parentUnitId: extra.$2));
            return viewModel;
          },
          child: const ExerciseScreen(),
        );
      },
    ),
    GoRoute(
      path: '/learn',
      builder: (context, state) {
        final stepId = state.uri.queryParameters['step'];
        if (stepId == null) return const StepComingSoonScreen();
        return ChangeNotifierProvider<LearnViewModel>(
          create: (context) {
            final viewModel = LearnViewModel(context.read<AppUserRepository>());
            unawaited(viewModel.open(stepId));
            return viewModel;
          },
          child: const LearnScreen(),
        );
      },
    ),
    GoRoute(
      path: '/course',
      builder: (context, state) =>
          Scaffold(appBar: AppBar(), body: const CourseScreen()),
    ),
    GoRoute(
      path: '/lesson',
      builder: (context, state) {
        final lessonId = state.extra;
        final course = context.read<CourseViewModel>().data;
        if (lessonId is! String || course == null) {
          return const StepComingSoonScreen();
        }
        return ChangeNotifierProvider<LessonViewModel>(
          create: (context) {
            final viewModel = LessonViewModel(
              context.read<CourseRepository>(),
              context.read<LessonEngine>(),
            );
            unawaited(viewModel.start(course, lessonId));
            return viewModel;
          },
          child: const LessonScreen(),
        );
      },
    ),
    // A lesson step of «Сегодня» opens the next lesson of the course and
    // returns `true` once it is passed (review F38.2).
    GoRoute(
      path: '/lesson-next',
      builder: (context, state) => ChangeNotifierProvider<LessonViewModel>(
        create: (context) {
          final viewModel = LessonViewModel(
            context.read<CourseRepository>(),
            context.read<LessonEngine>(),
          );
          final course = context.read<CourseViewModel>();
          unawaited(() async {
            if (course.data == null) await course.load();
            await viewModel.startNext(course.data);
          }());
          return viewModel;
        },
        child: const LessonScreen(),
      ),
    ),
    // A skill step of «Сегодня»: its review rates the skill in the plan.
    GoRoute(
      path: '/skill',
      builder: (context, state) {
        final unitId = state.uri.queryParameters['unit'];
        if (unitId == null) return const StepComingSoonScreen();
        return ChangeNotifierProvider<SkillReviewViewModel>(
          create: (context) =>
              SkillReviewViewModel(context.read<AppUserRepository>(), unitId),
          child: const SkillReviewScreen(),
        );
      },
    ),
    GoRoute(
      path: '/progress/surah',
      builder: (context, state) => switch (state.extra) {
        final int surah => SurahProgressScreen(surah: surah),
        _ => const StepComingSoonScreen(),
      },
    ),
    GoRoute(
      path: '/report',
      builder: (context, state) => ChangeNotifierProvider<ReportViewModel>(
        create: (context) => ReportViewModel(
          context.read<AppUserRepository>(),
          context.read<DeviceService>(),
          failure: state.extra is String ? state.extra! as String : null,
        ),
        child: const ReportScreen(),
      ),
    ),
    GoRoute(
      path: '/reminders',
      builder: (context, state) => const RemindersScreen(),
    ),
    GoRoute(
      path: '/tajweed',
      builder: (context, state) => const TajweedScreen(),
    ),
    GoRoute(
      path: '/soon',
      builder: (context, state) => const StepComingSoonScreen(),
    ),
  ],
);

/// Where a step of “Today” is read: steps with words open the reading
/// screen with their range; others (lessons) are not built yet.
String locationOfStep(TodayStepData step) {
  final from = step.from;
  final to = step.to;
  if (step.kind == TodayStepKind.lesson) return '/lesson-next';
  if (step.kind == TodayStepKind.skill) {
    final unitId = step.unitId;
    return unitId == null
        ? '/course'
        : Uri(path: '/skill', queryParameters: {'unit': unitId}).toString();
  }
  if (from == null || to == null) return '/soon';
  // New material is learned step by step (13.6, ЗН-01), and a learning
  // that stopped midway goes on there (ЗН-04, review F37.2). Without voice
  // the learning offers self-check step by step instead of skipping it.
  if (step.unitId != null &&
      (step.continuesLearning ||
          step.reason == TodayStepReason.newMaterial ||
          step.reason == TodayStepReason.yesterdayNew)) {
    return Uri(path: '/learn', queryParameters: {'step': step.id}).toString();
  }
  // Without the model or the free voice checks: self-check (13.2).
  return selfCheckLocation(
    from,
    to,
    stepId: step.id,
    path: step.selfCheck ? '/self' : '/read',
  );
}

/// Where a request for `/read` really goes (13.2, review N48.1): in
/// release mode Г review goes to `/self` before any text is shown, unless
/// reading with support was chosen (`mode=supported`); `null` keeps it.
Future<String?> readRedirect(AppUserRepository user, Uri uri) async {
  final query = uri.queryParameters;
  if (query['mode'] == ReadMode.supported.name) return null;
  return switch (await user.reviewsWithVoice()) {
    Ok(value: false) => Uri(
      path: '/self',
      queryParameters: {
        for (final key in const ['from', 'to', 'step'])
          if (query[key] case final String value) key: value,
      },
    ).toString(),
    _ => null,
  };
}

/// The self-check (or, with [path], reading) of [from]–[to].
String selfCheckLocation(
  WordKey from,
  WordKey to, {
  String? stepId,
  String path = '/self',
  String? mode,
}) => Uri(
  path: path,
  queryParameters: {
    'from': '$from',
    'to': '$to',
    'step': ?stepId,
    'mode': ?mode,
  },
).toString();

/// A link is outside data: a malformed key opens the whole prototype.
WordKey? _wordKey(String? value) {
  final parts = value?.split(':').map(int.tryParse).toList();
  if (parts case [final int surah, final int ayah, final int word]
      when surah >= 1 && surah <= 114 && ayah >= 1 && word >= 1) {
    return WordKey(surah, ayah, word);
  }
  return null;
}
