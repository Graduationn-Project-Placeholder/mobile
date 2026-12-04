import '../config/app_config.dart';
import 'package:ecowatt/l10n/app_localizations.dart';

/// Handoff item 12: a complaint carries at most 3 photos.
///
/// The database refuses a fourth photo with a trigger on storage.objects. This
/// keeps the same limit in the app, so the person sees the limit while choosing
/// photos instead of getting a storage error after the upload starts. Any screen
/// that picks complaint photos must add them through [add] rather than appending
/// to its own list.
class ComplaintPhotos {
  const ComplaintPhotos._();

  /// The cap, in photos per complaint.
  static int get max => AppConfig.maxComplaintPhotos;

  /// True when one more photo may be added to a complaint that already holds
  /// [currentCount].
  static bool canAdd(int currentCount) => currentCount < max;

  /// Returns [existing] plus as many of [paths] as fit under the cap, in order.
  /// Anything past the cap is dropped rather than rejected, so a multi-select
  /// that returns four photos still keeps the first three.
  static List<String> add(List<String> existing, Iterable<String> paths) {
    final merged = <String>[...existing];
    for (final path in paths) {
      if (!canAdd(merged.length)) break;
      merged.add(path);
    }
    return List.unmodifiable(merged);
  }

  /// The sentence shown when the cap is reached.
  static String limitMessage(AppLocalizations l10n) =>
      l10n.complaintPhotoLimit(max);
}
