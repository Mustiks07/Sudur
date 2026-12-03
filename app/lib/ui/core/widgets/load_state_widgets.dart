import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:sudur/config/app_config.dart';
import 'package:sudur/data/models/failure_reason.dart';
import 'package:sudur/l10n/app_localizations.dart';
import 'package:sudur/ui/core/theme/app_tokens.dart';

// Keep the constructor spelling consistent with the rest of the application.
// ignore_for_file: unnecessary_type_name_in_constructor

/// Calm placeholder shown only after the 300 ms loading threshold.
class AppSkeleton extends StatelessWidget {
  /// Creates a skeleton.
  const AppSkeleton({super.key});

  @override
  Widget build(BuildContext context) => ListView.separated(
    padding: const EdgeInsets.all(AppSpacing.large),
    itemCount: 4,
    separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.medium),
    itemBuilder: (_, index) => Container(
      height: index == 0 ? 32 : 72,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(AppRadius.medium),
      ),
    ),
  );
}

/// Recoverable, human-readable load error.
class AppErrorState extends StatelessWidget {
  /// Creates an error state.
  const AppErrorState({required this.onRetry, this.failure, super.key});

  /// Retry callback.
  final VoidCallback onRetry;

  /// What failed; its technical reason is shown in the development build
  /// only (type and safe message, no personal data).
  final Object? failure;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.large),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, size: 40),
            const SizedBox(height: AppSpacing.medium),
            Text(l10n.loadError, textAlign: TextAlign.center),
            if (failure case final failure?
                when context.read<AppConfig>() == AppConfig.dev) ...[
              const SizedBox(height: AppSpacing.small),
              SelectableText(
                technicalReason(failure),
                key: const ValueKey('error-technical-reason'),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: AppSpacing.medium),
            FilledButton(onPressed: onRetry, child: Text(l10n.retry)),
            TextButton(
              key: const ValueKey('error-report'),
              onPressed: () => GoRouter.of(context).push(
                '/report',
                extra: switch (failure) {
                  final failure? => technicalReason(failure),
                  null => null,
                },
              ),
              child: Text(l10n.reportProblem),
            ),
          ],
        ),
      ),
    );
  }
}
