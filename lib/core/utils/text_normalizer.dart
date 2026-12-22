final RegExp _punctuation = RegExp(r'[^\p{L}\p{M}\p{N}_\s]', unicode: true);
final RegExp _repeatedWhitespace = RegExp(r'\s+');

/// [input] reduced to what counts when comparing names: lowercase, without
/// punctuation, single spaces.
///
/// `\w` only covers ASCII, so names in other scripts used to become empty and
/// all match each other. A name made only of symbols ("!!!") is kept as is
/// for the same reason.
String normalizeForMatch(String input) {
  final lower = input.toLowerCase().trim();
  final normalized = lower
      .replaceAll(_punctuation, '')
      .replaceAll(_repeatedWhitespace, ' ')
      .trim();
  return normalized.isEmpty ? lower : normalized;
}
