/// ═══════════════════════════════════════════════════════════════════════
/// Brand icon asset paths — Google, Apple, social platforms, share sheet.
///
/// All icons live in `assets/icons/`. Use `Image.asset(...)` to render.
/// No emoji icons — all are proper SVG/PNG assets.
/// ═══════════════════════════════════════════════════════════════════════

library;

abstract final class AppIcons {
  // ── Auth providers ──────────────────────────────────────────────────
  static const String google = 'assets/icons/google.svg';
  static const String apple = 'assets/icons/apple.svg';
  static const String facebook = 'assets/icons/facebook.svg';

  // ── Share sheet platforms ────────────────────────────────────────────
  static const String shareWhatsApp = 'assets/icons/share_whatsapp.svg';
  static const String shareFacebook = 'assets/icons/share_facebook.svg';
  static const String shareX = 'assets/icons/share_x.svg';
  static const String shareInstagram = 'assets/icons/share_instagram.svg';
  static const String shareTelegram = 'assets/icons/share_telegram.svg';
  static const String shareSms = 'assets/icons/share_sms.svg';
  static const String shareEmail = 'assets/icons/share_email.svg';
  static const String shareCopyLink = 'assets/icons/share_copy_link.svg';

  // ── Profile social links ────────────────────────────────────────────
  static const String socialFacebook = 'assets/icons/social_facebook.svg';
  static const String socialX = 'assets/icons/social_x.svg';
  static const String socialInstagram = 'assets/icons/social_instagram.svg';
  static const String socialYouTube = 'assets/icons/social_youtube.svg';
  static const String socialLinkedIn = 'assets/icons/social_linkedin.svg';
  static const String socialTikTok = 'assets/icons/social_tiktok.svg';

  // ── Content distribution ────────────────────────────────────────────
  static const String distributionApple = 'assets/icons/distribution_apple.svg';
  static const String distributionSpotify = 'assets/icons/distribution_spotify.svg';
  static const String distributionGoogle = 'assets/icons/distribution_google.svg';
  static const String distributionAmazon = 'assets/icons/distribution_amazon.svg';
  static const String distributioniHeart = 'assets/icons/distribution_iheart.svg';
  static const String distributionOvercast = 'assets/icons/distribution_overcast.svg';
  static const String distributionPocketcast = 'assets/icons/distribution_pocketcast.svg';
  static const String distributionCastro = 'assets/icons/distribution_castro.svg';
  static const String distributionRss = 'assets/icons/distribution_rss.svg';

  // ── In-room share ───────────────────────────────────────────────────
  static const String shareQR = 'assets/icons/share_qr.svg';

  // ── Feature icons ───────────────────────────────────────────────────
  static const String bible = 'assets/icons/bible.svg';
  static const String recording = 'assets/icons/recording.svg';
  static const String coins = 'assets/icons/coins.svg';
  static const String wallet = 'assets/icons/wallet.svg';
  static const String verified = 'assets/icons/verified.svg';

  // ── Brand color hex for SVG tinting (if needed) ─────────────────────
  static const String googleBlue = '#4285F4';
  static const String googleRed = '#EA4335';
  static const String googleYellow = '#FBBC05';
  static const String googleGreen = '#34A853';
  static const String whatsappGreen = '#25D366';
  static const String facebookBlue = '#1877F2';
  static const String xBlack = '#000000';
  static const String telegramBlue = '#26A5E4';
  static const String smsGreen = '#4CAF50';
  static const String youtubeRed = '#FF0000';
  static const String linkedInBlue = '#0A66C2';
}
