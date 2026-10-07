/// ════════════════════════════════════════════════════════════════════════════
/// EcoCast Icon Tokens — Professional Icon System
///
/// Uses Phosphor Regular/Fill glyphs from the phosphor_flutter font assets.
/// Consistent stroke weight (1.5px), 24×24 optical sizing, semantic naming.
/// NEVER use emojis as UI icons. NEVER mix icon styles.
/// ════════════════════════════════════════════════════════════════════════════

library;

import 'package:flutter/material.dart';

enum PhosphorIconsStyle { regular, fill }

class PhosphorIcons {
  static const arrowClockwise = _PhosphorIconBuilder(0xe036);
  static const arrowDown = _PhosphorIconBuilder(0xe03e);
  static const arrowLeft = _PhosphorIconBuilder(0xe058);
  static const arrowRight = _PhosphorIconBuilder(0xe06c);
  static const arrowsDownUp = _PhosphorIconBuilder(0xe098);
  static const arrowsIn = _PhosphorIconBuilder(0xe09a);
  static const arrowsInCardinal = _PhosphorIconBuilder(0xe09c);
  static const arrowsOut = _PhosphorIconBuilder(0xe0a2);
  static const arrowsOutCardinal = _PhosphorIconBuilder(0xe0a4);
  static const arrowUp = _PhosphorIconBuilder(0xe08e);
  static const bell = _PhosphorIconBuilder(0xe0ce);
  static const bellSlash = _PhosphorIconBuilder(0xe0d4);
  static const bookmark = _PhosphorIconBuilder(0xe0e8);
  static const broadcast = _PhosphorIconBuilder(0xe0f2);
  static const camera = _PhosphorIconBuilder(0xe10e);
  static const caretDown = _PhosphorIconBuilder(0xe136);
  static const caretLeft = _PhosphorIconBuilder(0xe138);
  static const caretRight = _PhosphorIconBuilder(0xe13a);
  static const caretUp = _PhosphorIconBuilder(0xe13c);
  static const cellSignalFull = _PhosphorIconBuilder(0xe142);
  static const cellSignalLow = _PhosphorIconBuilder(0xe146);
  static const cellSignalX = _PhosphorIconBuilder(0xe14e);
  static const chat = _PhosphorIconBuilder(0xe15c);
  static const chatText = _PhosphorIconBuilder(0xe17a);
  static const check = _PhosphorIconBuilder(0xe182);
  static const checkCircle = _PhosphorIconBuilder(0xe184);
  static const checkFat = _PhosphorIconBuilder(0xeba6);
  static const circle = _PhosphorIconBuilder(0xe18a);
  static const clockCounterClockwise = _PhosphorIconBuilder(0xe1a0);
  static const coin = _PhosphorIconBuilder(0xe60e);
  static const coinVertical = _PhosphorIconBuilder(0xeb48);
  static const columns = _PhosphorIconBuilder(0xe546);
  static const compass = _PhosphorIconBuilder(0xe1c8);
  static const copy = _PhosphorIconBuilder(0xe1ca);
  static const diamond = _PhosphorIconBuilder(0xe1ec);
  static const dotsThree = _PhosphorIconBuilder(0xe1fe);
  static const dotsThreeVertical = _PhosphorIconBuilder(0xe208);
  static const download = _PhosphorIconBuilder(0xe20a);
  static const eye = _PhosphorIconBuilder(0xe220);
  static const eyeSlash = _PhosphorIconBuilder(0xe224);
  static const fastForward = _PhosphorIconBuilder(0xe6a6);
  static const fingerprint = _PhosphorIconBuilder(0xe23e);
  static const fire = _PhosphorIconBuilder(0xe242);
  static const folderOpen = _PhosphorIconBuilder(0xe256);
  static const funnel = _PhosphorIconBuilder(0xe266);
  static const gear = _PhosphorIconBuilder(0xe270);
  static const gearSix = _PhosphorIconBuilder(0xe272);
  static const gift = _PhosphorIconBuilder(0xe276);
  static const gridFour = _PhosphorIconBuilder(0xe296);
  static const hand = _PhosphorIconBuilder(0xe298);
  static const handsClapping = _PhosphorIconBuilder(0xe6a0);
  static const handsPraying = _PhosphorIconBuilder(0xecc8);
  static const handWaving = _PhosphorIconBuilder(0xe580);
  static const headphones = _PhosphorIconBuilder(0xe2a6);
  static const heart = _PhosphorIconBuilder(0xe2a8);
  static const heartBreak = _PhosphorIconBuilder(0xebe8);
  static const house = _PhosphorIconBuilder(0xe2c2);
  static const identificationBadge = _PhosphorIconBuilder(0xe6f6);
  static const image = _PhosphorIconBuilder(0xe2ca);
  static const info = _PhosphorIconBuilder(0xe2ce);
  static const key = _PhosphorIconBuilder(0xe2d6);
  static const list = _PhosphorIconBuilder(0xe2f0);
  static const listNumbers = _PhosphorIconBuilder(0xe2f6);
  static const lock = _PhosphorIconBuilder(0xe2fa);
  static const lockOpen = _PhosphorIconBuilder(0xe306);
  static const magnifyingGlass = _PhosphorIconBuilder(0xe30c);
  static const microphone = _PhosphorIconBuilder(0xe326);
  static const microphoneSlash = _PhosphorIconBuilder(0xe328);
  static const microphoneStage = _PhosphorIconBuilder(0xe75c);
  static const musicNotes = _PhosphorIconBuilder(0xe340);
  static const pause = _PhosphorIconBuilder(0xe39e);
  static const pencil = _PhosphorIconBuilder(0xe3ae);
  static const play = _PhosphorIconBuilder(0xe3d0);
  static const playCircle = _PhosphorIconBuilder(0xe3d2);
  static const playlist = _PhosphorIconBuilder(0xe6aa);
  static const plus = _PhosphorIconBuilder(0xe3d4);
  static const plusCircle = _PhosphorIconBuilder(0xe3d6);
  static const question = _PhosphorIconBuilder(0xe3e8);
  static const record = _PhosphorIconBuilder(0xe3ee);
  static const repeat = _PhosphorIconBuilder(0xe3f6);
  static const repeatOnce = _PhosphorIconBuilder(0xe3f8);
  static const rewind = _PhosphorIconBuilder(0xe6a8);
  static const rss = _PhosphorIconBuilder(0xe400);
  static const share = _PhosphorIconBuilder(0xe406);
  static const shareNetwork = _PhosphorIconBuilder(0xe408);
  static const shield = _PhosphorIconBuilder(0xe40a);
  static const shieldCheck = _PhosphorIconBuilder(0xe40c);
  static const shuffle = _PhosphorIconBuilder(0xe422);
  static const skipBack = _PhosphorIconBuilder(0xe5a4);
  static const skipForward = _PhosphorIconBuilder(0xe5a6);
  static const slidersHorizontal = _PhosphorIconBuilder(0xe434);
  static const smiley = _PhosphorIconBuilder(0xe436);
  static const smileyAngry = _PhosphorIconBuilder(0xec62);
  static const smileyMeh = _PhosphorIconBuilder(0xe43a);
  static const smileySad = _PhosphorIconBuilder(0xe43e);
  static const smileyWink = _PhosphorIconBuilder(0xe666);
  static const speakerHigh = _PhosphorIconBuilder(0xe44a);
  static const speakerLow = _PhosphorIconBuilder(0xe44c);
  static const speakerSimpleHigh = _PhosphorIconBuilder(0xe450);
  static const speakerSlash = _PhosphorIconBuilder(0xe45a);
  static const speakerX = _PhosphorIconBuilder(0xe45c);
  static const speedometer = _PhosphorIconBuilder(0xee74);
  static const star = _PhosphorIconBuilder(0xe46a);
  static const stop = _PhosphorIconBuilder(0xe46c);
  static const stopCircle = _PhosphorIconBuilder(0xe46e);
  static const thumbsDown = _PhosphorIconBuilder(0xe48c);
  static const thumbsUp = _PhosphorIconBuilder(0xe48e);
  static const toggleLeft = _PhosphorIconBuilder(0xe674);
  static const trash = _PhosphorIconBuilder(0xe4a6);
  static const tray = _PhosphorIconBuilder(0xe4aa);
  static const upload = _PhosphorIconBuilder(0xe4be);
  static const user = _PhosphorIconBuilder(0xe4c2);
  static const userCheck = _PhosphorIconBuilder(0xeafa);
  static const userCircle = _PhosphorIconBuilder(0xe4c4);
  static const userGear = _PhosphorIconBuilder(0xe4cc);
  static const userMinus = _PhosphorIconBuilder(0xe4ce);
  static const userPlus = _PhosphorIconBuilder(0xe4d0);
  static const users = _PhosphorIconBuilder(0xe4d6);
  static const usersThree = _PhosphorIconBuilder(0xe68e);
  static const videoCamera = _PhosphorIconBuilder(0xe4da);
  static const wallet = _PhosphorIconBuilder(0xe68a);
  static const warning = _PhosphorIconBuilder(0xe4e0);
  static const warningCircle = _PhosphorIconBuilder(0xe4e2);
  static const x = _PhosphorIconBuilder(0xe4f6);
  static const xCircle = _PhosphorIconBuilder(0xe4f8);
}

class _PhosphorIconBuilder {
  const _PhosphorIconBuilder(this.codePoint);

  final int codePoint;

  // IconData must be created dynamically because the font family depends on style.
  IconData call([PhosphorIconsStyle style = PhosphorIconsStyle.regular]) =>
      IconData(
        // ignore: non_const_argument_for_const_parameter
        codePoint,
        // ignore: non_const_argument_for_const_parameter
        fontFamily: style == PhosphorIconsStyle.fill
            ? 'PhosphorFill'
            : 'PhosphorRegular',
        fontPackage: 'phosphor_flutter',
        matchTextDirection: true,
      );
}

class IconTokens {
  const IconTokens();

  // ════════════════════════════════════════════════════════════════════════════
  // ICON SIZES — Optical sizing scale
  // ════════════════════════════════════════════════════════════════════════════
  double get xs => 16; // Inline with caption text
  double get sm => 20; // Inline with body text, compact buttons
  double get md => 24; // Standard UI icons (default)
  double get lg => 28; // Prominent actions, tab icons
  double get xl => 32; // Feature icons, empty states
  double get xxl => 40; // Hero icons, onboarding
  double get huge => 48; // Large illustrations
  double get massive => 64; // Hero illustrations

  // ════════════════════════════════════════════════════════════════════════════
  // NAVIGATION / CHROME
  // ════════════════════════════════════════════════════════════════════════════
  IconData get home => PhosphorIcons.house();
  IconData get homeFill => PhosphorIcons.house(PhosphorIconsStyle.fill);
  IconData get discover => PhosphorIcons.compass();
  IconData get discoverFill => PhosphorIcons.compass(PhosphorIconsStyle.fill);
  IconData get live => PhosphorIcons.broadcast();
  IconData get liveFill => PhosphorIcons.broadcast(PhosphorIconsStyle.fill);
  IconData get library => PhosphorIcons.folderOpen();
  IconData get libraryFill => PhosphorIcons.folderOpen(PhosphorIconsStyle.fill);
  IconData get profile => PhosphorIcons.user();
  IconData get profileFill => PhosphorIcons.user(PhosphorIconsStyle.fill);

  // ════════════════════════════════════════════════════════════════════════════
  // PLAYBACK / AUDIO
  // ════════════════════════════════════════════════════════════════════════════
  IconData get play => PhosphorIcons.play();
  IconData get playFill => PhosphorIcons.play(PhosphorIconsStyle.fill);
  IconData get pause => PhosphorIcons.pause();
  IconData get pauseFill => PhosphorIcons.pause(PhosphorIconsStyle.fill);
  IconData get stop => PhosphorIcons.stop();
  IconData get stopFill => PhosphorIcons.stop(PhosphorIconsStyle.fill);
  IconData get skipNext => PhosphorIcons.skipForward();
  IconData get skipPrevious => PhosphorIcons.skipBack();
  IconData get forward15 => PhosphorIcons.fastForward();
  IconData get rewind15 => PhosphorIcons.rewind();
  IconData get repeat => PhosphorIcons.repeat();
  IconData get repeatOnce => PhosphorIcons.repeatOnce();
  IconData get shuffle => PhosphorIcons.shuffle();
  IconData get speed => PhosphorIcons.speedometer();

  // Volume
  IconData get volumeHigh => PhosphorIcons.speakerHigh();
  IconData get volumeMedium => PhosphorIcons.speakerSimpleHigh();
  IconData get volumeLow => PhosphorIcons.speakerLow();
  IconData get volumeMute => PhosphorIcons.speakerX();
  IconData get volumeSlash => PhosphorIcons.speakerSlash();

  // Queue & History
  IconData get queue => PhosphorIcons.listNumbers();
  IconData get history => PhosphorIcons.clockCounterClockwise();
  IconData get nowPlaying => PhosphorIcons.musicNotes();

  // ════════════════════════════════════════════════════════════════════════════
  // LIVE ROOM / STREAMING
  // ════════════════════════════════════════════════════════════════════════════
  IconData get mic => PhosphorIcons.microphone();
  IconData get micFill => PhosphorIcons.microphone(PhosphorIconsStyle.fill);
  IconData get micSlash => PhosphorIcons.microphoneSlash();
  IconData get micStage => PhosphorIcons.microphoneStage();

  IconData get headphones => PhosphorIcons.headphones();
  IconData get speaker => PhosphorIcons.speakerHigh();

  // Call-in / Speaking
  IconData get handRaise => PhosphorIcons.hand();
  IconData get handRaiseFill => PhosphorIcons.hand(PhosphorIconsStyle.fill);
  IconData get handPending => PhosphorIcons.handWaving();
  IconData get userPlus => PhosphorIcons.userPlus();
  IconData get userCheck => PhosphorIcons.userCheck();
  IconData get userX => PhosphorIcons.userMinus();

  // Host controls
  IconData get userList => PhosphorIcons.users();
  IconData get userGear => PhosphorIcons.userGear();
  IconData get userLock => PhosphorIcons.userMinus();
  IconData get userShield => PhosphorIcons.shieldCheck();
  IconData get record => PhosphorIcons.record();
  IconData get recordFill => PhosphorIcons.record(PhosphorIconsStyle.fill);
  IconData get stopCircle => PhosphorIcons.stopCircle();
  IconData get settings => PhosphorIcons.gear();
  IconData get settingsSix => PhosphorIcons.gearSix();
  IconData get moreVertical => PhosphorIcons.dotsThreeVertical();
  IconData get moreHorizontal => PhosphorIcons.dotsThree();

  // Live indicator
  IconData get liveDot => PhosphorIcons.circle();
  IconData get liveDotFill => PhosphorIcons.circle(PhosphorIconsStyle.fill);
  IconData get signalHigh => PhosphorIcons.cellSignalFull();
  IconData get signalLow => PhosphorIcons.cellSignalLow();
  IconData get signalX => PhosphorIcons.cellSignalX();

  // ════════════════════════════════════════════════════════════════════════════
  // INTERACTIONS / SOCIAL
  // ════════════════════════════════════════════════════════════════════════════
  IconData get heart => PhosphorIcons.heart();
  IconData get heartFill => PhosphorIcons.heart(PhosphorIconsStyle.fill);
  IconData get heartBreak => PhosphorIcons.heartBreak();
  IconData get like => PhosphorIcons.thumbsUp();
  IconData get likeFill => PhosphorIcons.thumbsUp(PhosphorIconsStyle.fill);
  IconData get dislike => PhosphorIcons.thumbsDown();
  IconData get comment => PhosphorIcons.chat();
  IconData get commentFill => PhosphorIcons.chat(PhosphorIconsStyle.fill);
  IconData get commentText => PhosphorIcons.chatText();
  IconData get share => PhosphorIcons.share();
  IconData get shareNetwork => PhosphorIcons.shareNetwork();
  IconData get reply => PhosphorIcons.arrowLeft();
  IconData get repost => PhosphorIcons.repeat();

  // Reactions
  IconData get emojiHappy => PhosphorIcons.smiley();
  IconData get emojiSad => PhosphorIcons.smileySad();
  IconData get emojiSurprise => PhosphorIcons.smileyMeh();
  IconData get emojiAngry => PhosphorIcons.smileyAngry();
  IconData get emojiHeartEyes => PhosphorIcons.smileyWink();
  IconData get emojiFire => PhosphorIcons.fire();
  IconData get emojiClap => PhosphorIcons.handsClapping();
  IconData get emojiPray => PhosphorIcons.handsPraying();

  // Gifts
  IconData get gift => PhosphorIcons.gift();
  IconData get giftFill => PhosphorIcons.gift(PhosphorIconsStyle.fill);
  IconData get coin => PhosphorIcons.coin();
  IconData get coinVertical => PhosphorIcons.coinVertical();
  IconData get wallet => PhosphorIcons.wallet();
  IconData get diamond => PhosphorIcons.diamond();

  // ════════════════════════════════════════════════════════════════════════════
  // CONTENT / MEDIA
  // ════════════════════════════════════════════════════════════════════════════
  IconData get podcast => PhosphorIcons.rss();
  IconData get podcastFill => PhosphorIcons.rss(PhosphorIconsStyle.fill);
  IconData get episode => PhosphorIcons.playCircle();
  IconData get episodeFill => PhosphorIcons.playCircle(PhosphorIconsStyle.fill);
  IconData get episodeList => PhosphorIcons.listNumbers();
  IconData get download => PhosphorIcons.download();
  IconData get downloadFill => PhosphorIcons.download(PhosphorIconsStyle.fill);
  IconData get bookmark => PhosphorIcons.bookmark();
  IconData get bookmarkFill => PhosphorIcons.bookmark(PhosphorIconsStyle.fill);
  IconData get playlist => PhosphorIcons.playlist();
  IconData get playlistFill => PhosphorIcons.playlist(PhosphorIconsStyle.fill);

  // Creator
  IconData get edit => PhosphorIcons.pencil();
  IconData get editFill => PhosphorIcons.pencil(PhosphorIconsStyle.fill);
  IconData get plus => PhosphorIcons.plus();
  IconData get plusCircle => PhosphorIcons.plusCircle();
  IconData get camera => PhosphorIcons.camera();
  IconData get cameraFill => PhosphorIcons.camera(PhosphorIconsStyle.fill);
  IconData get image => PhosphorIcons.image();
  IconData get video => PhosphorIcons.videoCamera();
  IconData get videoFill => PhosphorIcons.videoCamera(PhosphorIconsStyle.fill);
  IconData get upload => PhosphorIcons.upload();
  IconData get trash => PhosphorIcons.trash();
  IconData get duplicate => PhosphorIcons.copy();

  // ════════════════════════════════════════════════════════════════════════════
  // SEARCH / FILTER / SORT
  // ════════════════════════════════════════════════════════════════════════════
  IconData get search => PhosphorIcons.magnifyingGlass();
  IconData get searchFill =>
      PhosphorIcons.magnifyingGlass(PhosphorIconsStyle.fill);
  IconData get filter => PhosphorIcons.funnel();
  IconData get filterFill => PhosphorIcons.funnel(PhosphorIconsStyle.fill);
  IconData get sort => PhosphorIcons.arrowsDownUp();
  IconData get sortAsc => PhosphorIcons.arrowUp();
  IconData get sortDesc => PhosphorIcons.arrowDown();
  IconData get grid => PhosphorIcons.gridFour();
  IconData get list => PhosphorIcons.list();
  IconData get columns => PhosphorIcons.columns();

  // ════════════════════════════════════════════════════════════════════════════
  // USER / PROFILE / SOCIAL
  // ════════════════════════════════════════════════════════════════════════════
  IconData get user => PhosphorIcons.user();
  IconData get userFill => PhosphorIcons.user(PhosphorIconsStyle.fill);
  IconData get userCircle => PhosphorIcons.userCircle();
  IconData get users => PhosphorIcons.users();
  IconData get usersThree => PhosphorIcons.usersThree();
  IconData get follow => PhosphorIcons.userPlus();
  IconData get following => PhosphorIcons.userCheck();
  IconData get block => PhosphorIcons.userMinus();
  IconData get verified => PhosphorIcons.shieldCheck();
  IconData get verifiedFill =>
      PhosphorIcons.shieldCheck(PhosphorIconsStyle.fill);
  IconData get star => PhosphorIcons.star();
  IconData get starFill => PhosphorIcons.star(PhosphorIconsStyle.fill);
  IconData get bell => PhosphorIcons.bell();
  IconData get bellFill => PhosphorIcons.bell(PhosphorIconsStyle.fill);
  IconData get bellSlash => PhosphorIcons.bellSlash();
  IconData get inbox => PhosphorIcons.tray();

  // ════════════════════════════════════════════════════════════════════════════
  // SETTINGS / SYSTEM
  // ════════════════════════════════════════════════════════════════════════════
  IconData get gear => PhosphorIcons.gear();
  IconData get gearSix => PhosphorIcons.gearSix();
  IconData get sliders => PhosphorIcons.slidersHorizontal();
  IconData get toggles => PhosphorIcons.toggleLeft();
  IconData get lock => PhosphorIcons.lock();
  IconData get lockOpen => PhosphorIcons.lockOpen();
  IconData get key => PhosphorIcons.key();
  IconData get shield => PhosphorIcons.shield();
  IconData get shieldCheck => PhosphorIcons.shieldCheck();
  IconData get eye => PhosphorIcons.eye();
  IconData get eyeSlash => PhosphorIcons.eyeSlash();
  IconData get fingerprint => PhosphorIcons.fingerprint();
  IconData get faceId => PhosphorIcons.identificationBadge();

  // ════════════════════════════════════════════════════════════════════════════
  // NAVIGATION / DIRECTIONAL
  // ════════════════════════════════════════════════════════════════════════════
  IconData get chevronLeft => PhosphorIcons.caretLeft();
  IconData get chevronRight => PhosphorIcons.caretRight();
  IconData get chevronUp => PhosphorIcons.caretUp();
  IconData get chevronDown => PhosphorIcons.caretDown();
  IconData get arrowLeft => PhosphorIcons.arrowLeft();
  IconData get arrowRight => PhosphorIcons.arrowRight();
  IconData get arrowUp => PhosphorIcons.arrowUp();
  IconData get arrowDown => PhosphorIcons.arrowDown();
  IconData get expand => PhosphorIcons.arrowsOut();
  IconData get collapse => PhosphorIcons.arrowsIn();
  IconData get fullscreen => PhosphorIcons.arrowsOutCardinal();
  IconData get minimize => PhosphorIcons.arrowsInCardinal();

  // ════════════════════════════════════════════════════════════════════════════
  // STATUS / FEEDBACK
  // ════════════════════════════════════════════════════════════════════════════
  IconData get check => PhosphorIcons.check();
  IconData get checkCircle => PhosphorIcons.checkCircle();
  IconData get checkFat => PhosphorIcons.checkFat();
  IconData get x => PhosphorIcons.x();
  IconData get xCircle => PhosphorIcons.xCircle();
  IconData get info => PhosphorIcons.info();
  IconData get warning => PhosphorIcons.warning();
  IconData get warningCircle => PhosphorIcons.warningCircle();
  IconData get errorCircle => PhosphorIcons.xCircle(PhosphorIconsStyle.fill);
  IconData get question => PhosphorIcons.question();
  IconData get help => PhosphorIcons.question();
  IconData get loading => PhosphorIcons.arrowClockwise();

  // ════════════════════════════════════════════════════════════════════════════
  // BRAND / PLATFORM (Use official brand assets via flutter_svg)
  // ════════════════════════════════════════════════════════════════════════════
  // These are handled via AppIcons (SVG assets) — see app_icons.dart
  // Google, Apple, Facebook, X, Instagram, TikTok, YouTube, Spotify, etc.
}
