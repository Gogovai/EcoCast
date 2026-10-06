/// ════════════════════════════════════════════════════════════════════════════
/// EcoCast Icon Tokens — Professional Icon System
///
/// Uses Phosphor Icons (duotone) via phosphor_flutter package.
/// Consistent stroke weight (1.5px), 24×24 optical sizing, semantic naming.
/// NEVER use emojis as UI icons. NEVER mix icon styles.
/// ════════════════════════════════════════════════════════════════════════════

library;

import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

class IconTokens {
  const IconTokens();

  // ════════════════════════════════════════════════════════════════════════════
  // ICON SIZES — Optical sizing scale
  // ════════════════════════════════════════════════════════════════════════════
  double get xs => 16;      // Inline with caption text
  double get sm => 20;      // Inline with body text, compact buttons
  double get md => 24;      // Standard UI icons (default)
  double get lg => 28;      // Prominent actions, tab icons
  double get xl => 32;      // Feature icons, empty states
  double get xxl => 40;     // Hero icons, onboarding
  double get huge => 48;    // Large illustrations
  double get massive => 64; // Hero illustrations

  // ════════════════════════════════════════════════════════════════════════════
  // NAVIGATION / CHROME
  // ════════════════════════════════════════════════════════════════════════════
  IconData get home => PhosphorIcons.house;
  IconData get homeFill => PhosphorIcons.houseFill;
  IconData get discover => PhosphorIcons.compass;
  IconData get discoverFill => PhosphorIcons.compassFill;
  IconData get live => PhosphorIcons.broadcast;
  IconData get liveFill => PhosphorIcons.broadcastFill;
  IconData get library => PhosphorIcons.folderOpen;
  IconData get libraryFill => PhosphorIcons.folderOpenFill;
  IconData get profile => PhosphorIcons.user;
  IconData get profileFill => PhosphorIcons.userFill;

  // ════════════════════════════════════════════════════════════════════════════
  // PLAYBACK / AUDIO
  // ════════════════════════════════════════════════════════════════════════════
  IconData get play => PhosphorIcons.play;
  IconData get playFill => PhosphorIcons.playFill;
  IconData get pause => PhosphorIcons.pause;
  IconData get pauseFill => PhosphorIcons.pauseFill;
  IconData get stop => PhosphorIcons.stop;
  IconData get stopFill => PhosphorIcons.stopFill;
  IconData get skipNext => PhosphorIcons.skipForward;
  IconData get skipPrevious => PhosphorIcons.skipBack;
  IconData get forward15 => PhosphorIcons.fastForward;
  IconData get rewind15 => PhosphorIcons.fastBackward;
  IconData get repeat => PhosphorIcons.repeat;
  IconData get repeatOnce => PhosphorIcons.repeatOnce;
  IconData get shuffle => PhosphorIcons.shuffle;
  IconData get speed => PhosphorIcons.speedometer;

  // Volume
  IconData get volumeHigh => PhosphorIcons.speakerHigh;
  IconData get volumeMedium => PhosphorIcons.speakerMedium;
  IconData get volumeLow => PhosphorIcons.speakerLow;
  IconData get volumeMute => PhosphorIcons.speakerX;
  IconData get volumeSlash => PhosphorIcons.speakerSlash;

  // Queue & History
  IconData get queue => PhosphorIcons.listNumbers;
  IconData get history => PhosphorIcons.clockCounterClockwise;
  IconData get nowPlaying => PhosphorIcons.musicNotes;

  // ════════════════════════════════════════════════════════════════════════════
  // LIVE ROOM / STREAMING
  // ════════════════════════════════════════════════════════════════════════════
  IconData get mic => PhosphorIcons.microphone;
  IconData get micFill => PhosphorIcons.microphoneFill;
  IconData get micSlash => PhosphorIcons.microphoneSlash;
  IconData get micStage => PhosphorIcons.microphoneStage;

  IconData get headphones => PhosphorIcons.headphones;
  IconData get speaker => PhosphorIcons.speakerHigh;

  // Call-in / Speaking
  IconData get handRaise => PhosphorIcons.hand;
  IconData get handRaiseFill => PhosphorIcons.handFill;
  IconData get handPending => PhosphorIcons.handWaving;
  IconData get userPlus => PhosphorIcons.userPlus;
  IconData get userCheck => PhosphorIcons.userCheck;
  IconData get userX => PhosphorIcons.userX;

  // Host controls
  IconData get userList => PhosphorIcons.users;
  IconData get userGear => PhosphorIcons.userGear;
  IconData get userLock => PhosphorIcons.userLock;
  IconData get userShield => PhosphorIcons.userShield;
  IconData get record => PhosphorIcons.recordCircle;
  IconData get recordFill => PhosphorIcons.recordCircleFill;
  IconData get stopCircle => PhosphorIcons.stopCircle;
  IconData get settings => PhosphorIcons.gear;
  IconData get settingsSix => PhosphorIcons.gearSix;
  IconData get moreVertical => PhosphorIcons.dotsThreeVertical;
  IconData get moreHorizontal => PhosphorIcons.dotsThree;

  // Live indicator
  IconData get liveDot => PhosphorIcons.circle;
  IconData get liveDotFill => PhosphorIcons.circleFill;
  IconData get signalHigh => PhosphorIcons.signalHigh;
  IconData get signalLow => PhosphorIcons.signalLow;
  IconData get signalX => PhosphorIcons.signalX;

  // ════════════════════════════════════════════════════════════════════════════
  // INTERACTIONS / SOCIAL
  // ════════════════════════════════════════════════════════════════════════════
  IconData get heart => PhosphorIcons.heart;
  IconData get heartFill => PhosphorIcons.heartFill;
  IconData get heartBreak => PhosphorIcons.heartBreak;
  IconData get like => PhosphorIcons.thumbsUp;
  IconData get likeFill => PhosphorIcons.thumbsUpFill;
  IconData get dislike => PhosphorIcons.thumbsDown;
  IconData get comment => PhosphorIcons.chat;
  IconData get commentFill => PhosphorIcons.chatFill;
  IconData get commentText => PhosphorIcons.chatText;
  IconData get share => PhosphorIcons.share;
  IconData get shareNetwork => PhosphorIcons.shareNetwork;
  IconData get reply => PhosphorIcons.arrowLeft;
  IconData get repost => PhosphorIcons.repeat;

  // Reactions
  IconData get emojiHappy => PhosphorIcons.emojiHappy;
  IconData get emojiSad => PhosphorIcons.emojiSad;
  IconData get emojiSurprise => PhosphorIcons.emojiSurprise;
  IconData get emojiAngry => PhosphorIcons.emojiAngry;
  IconData get emojiHeartEyes => PhosphorIcons.emojiHeartEyes;
  IconData get emojiFire => PhosphorIcons.fire;
  IconData get emojiClap => PhosphorIcons.handClap;
  IconData get emojiPray => PhosphorIcons.handsPray;

  // Gifts
  IconData get gift => PhosphorIcons.gift;
  IconData get giftFill => PhosphorIcons.giftFill;
  IconData get coin => PhosphorIcons.coin;
  IconData get coinVertical => PhosphorIcons.coinVertical;
  IconData get wallet => PhosphorIcons.wallet;
  IconData get diamond => PhosphorIcons.diamond;

  // ════════════════════════════════════════════════════════════════════════════
  // CONTENT / MEDIA
  // ════════════════════════════════════════════════════════════════════════════
  IconData get podcast => PhosphorIcons.rss;
  IconData get podcastFill => PhosphorIcons.rssFill;
  IconData get episode => PhosphorIcons.playCircle;
  IconData get episodeFill => PhosphorIcons.playCircleFill;
  IconData get episodeList => PhosphorIcons.listNumbers;
  IconData get download => PhosphorIcons.download;
  IconData get downloadFill => PhosphorIcons.downloadFill;
  IconData get bookmark => PhosphorIcons.bookmark;
  IconData get bookmarkFill => PhosphorIcons.bookmarkFill;
  IconData get playlist => PhosphorIcons.playlist;
  IconData get playlistFill => PhosphorIcons.playlistFill;

  // Creator
  IconData get edit => PhosphorIcons.pencil;
  IconData get editFill => PhosphorIcons.pencilFill;
  IconData get plus => PhosphorIcons.plus;
  IconData get plusCircle => PhosphorIcons.plusCircle;
  IconData get camera => PhosphorIcons.camera;
  IconData get cameraFill => PhosphorIcons.cameraFill;
  IconData get image => PhosphorIcons.image;
  IconData get video => PhosphorIcons.videoCamera;
  IconData get videoFill => PhosphorIcons.videoCameraFill;
  IconData get upload => PhosphorIcons.upload;
  IconData get trash => PhosphorIcons.trash;
  IconData get duplicate => PhosphorIcons.copy;

  // ════════════════════════════════════════════════════════════════════════════
  // SEARCH / FILTER / SORT
  // ════════════════════════════════════════════════════════════════════════════
  IconData get search => PhosphorIcons.magnifyingGlass;
  IconData get searchFill => PhosphorIcons.magnifyingGlassFill;
  IconData get filter => PhosphorIcons.funnel;
  IconData get filterFill => PhosphorIcons.funnelFill;
  IconData get sort => PhosphorIcons.arrowsUpDown;
  IconData get sortAsc => PhosphorIcons.arrowUp;
  IconData get sortDesc => PhosphorIcons.arrowDown;
  IconData get grid => PhosphorIcons.gridFour;
  IconData get list => PhosphorIcons.list;
  IconData get columns => PhosphorIcons.columns;

  // ════════════════════════════════════════════════════════════════════════════
  // USER / PROFILE / SOCIAL
  // ════════════════════════════════════════════════════════════════════════════
  IconData get user => PhosphorIcons.user;
  IconData get userFill => PhosphorIcons.userFill;
  IconData get userCircle => PhosphorIcons.userCircle;
  IconData get users => PhosphorIcons.users;
  IconData get usersThree => PhosphorIcons.usersThree;
  IconData get follow => PhosphorIcons.userPlus;
  IconData get following => PhosphorIcons.userCheck;
  IconData get block => PhosphorIcons.userLock;
  IconData get verified => PhosphorIcons.shieldCheck;
  IconData get verifiedFill => PhosphorIcons.shieldCheckFill;
  IconData get star => PhosphorIcons.star;
  IconData get starFill => PhosphorIcons.starFill;
  IconData get bell => PhosphorIcons.bell;
  IconData get bellFill => PhosphorIcons.bellFill;
  IconData get bellSlash => PhosphorIcons.bellSlash;
  IconData get inbox => PhosphorIcons.inbox;

  // ════════════════════════════════════════════════════════════════════════════
  // SETTINGS / SYSTEM
  // ════════════════════════════════════════════════════════════════════════════
  IconData get gear => PhosphorIcons.gear;
  IconData get gearSix => PhosphorIcons.gearSix;
  IconData get sliders => PhosphorIcons.slidersHorizontal;
  IconData get toggles => PhosphorIcons.toggles;
  IconData get lock => PhosphorIcons.lock;
  IconData get lockOpen => PhosphorIcons.lockOpen;
  IconData get key => PhosphorIcons.key;
  IconData get shield => PhosphorIcons.shield;
  IconData get shieldCheck => PhosphorIcons.shieldCheck;
  IconData get eye => PhosphorIcons.eye;
  IconData get eyeSlash => PhosphorIcons.eyeSlash;
  IconData get fingerprint => PhosphorIcons.fingerprint;
  IconData get faceId => PhosphorIcons.faceId;

  // ════════════════════════════════════════════════════════════════════════════
  // NAVIGATION / DIRECTIONAL
  // ════════════════════════════════════════════════════════════════════════════
  IconData get chevronLeft => PhosphorIcons.caretLeft;
  IconData get chevronRight => PhosphorIcons.caretRight;
  IconData get chevronUp => PhosphorIcons.caretUp;
  IconData get chevronDown => PhosphorIcons.caretDown;
  IconData get arrowLeft => PhosphorIcons.arrowLeft;
  IconData get arrowRight => PhosphorIcons.arrowRight;
  IconData get arrowUp => PhosphorIcons.arrowUp;
  IconData get arrowDown => PhosphorIcons.arrowDown;
  IconData get expand => PhosphorIcons.arrowsOut;
  IconData get collapse => PhosphorIcons.arrowsIn;
  IconData get fullscreen => PhosphorIcons.arrowsOutCardinal;
  IconData get minimize => PhosphorIcons.arrowsInCardinal;

  // ════════════════════════════════════════════════════════════════════════════
  // STATUS / FEEDBACK
  // ════════════════════════════════════════════════════════════════════════════
  IconData get check => PhosphorIcons.check;
  IconData get checkCircle => PhosphorIcons.checkCircle;
  IconData get checkFat => PhosphorIcons.checkFat;
  IconData get x => PhosphorIcons.x;
  IconData get xCircle => PhosphorIcons.xCircle;
  IconData get info => PhosphorIcons.info;
  IconData get warning => PhosphorIcons.warning;
  IconData get warningCircle => PhosphorIcons.warningCircle;
  IconData get errorCircle => PhosphorIcons.xCircleFill;
  IconData get question => PhosphorIcons.question;
  IconData get help => PhosphorIcons.helpCircle;
  IconData get loading => PhosphorIcons.arrowClockwise;

  // ════════════════════════════════════════════════════════════════════════════
  // BRAND / PLATFORM (Use official brand assets via flutter_svg)
  // ════════════════════════════════════════════════════════════════════════════
  // These are handled via AppIcons (SVG assets) — see app_icons.dart
  // Google, Apple, Facebook, X, Instagram, TikTok, YouTube, Spotify, etc.
}