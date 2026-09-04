/// Global application constants (React source of truth: `src/App.tsx`,
/// `index.html`).
abstract final class AppConstants {
  /// EchoCast's own identity — the Audiomack-inspired design language is the
  /// visual system, never the product name.
  static const String appName = 'EchoCast';
  static const String tagline = 'Listen · Create · Earn';

  /// Phone-shell max width from the React app's outer container.
  static const double phoneShellMaxWidth = 430;
}
