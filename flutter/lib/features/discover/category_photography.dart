/// Real photographic covers for the backend-driven Discover categories.
///
/// Every source is a photograph from Unsplash, not generated artwork.
/// These are fixed image CDN URLs (not keyword searches), so the same
/// category keeps the same editorial image across app sessions.
/// Unsplash License: https://unsplash.com/license
///
/// Keep these files/photo identifiers credited in
/// docs/design/DISCOVER_CATEGORY_PHOTOS_2026-11-08.md.
const categoryPhotoIds = <String, String>{
  'technology': 'photo-1518770660439-4636190af475', // Circuit-board macro
  'business': 'photo-1497366811353-6870744d04b2', // Contemporary workplace
  'health': 'photo-1655913197692-012897652d13', // Medical stethoscope
  'finance': 'photo-1611974789855-9c2a0a7236a3', // Financial market graph
  'education': 'photo-1503676260728-1c00da094a0b', // Books and classroom materials
  'faith': 'photo-1519491050282-cf00c82424b4', // Church interior
  'comedy': 'photo-1747933891351-4c98829866b9', // Microphone on stage
  'sports': 'photo-1461896836934-ffe607ba8211', // Runner at starting line
  'science': 'photo-1532094349884-543bc11b234d', // Laboratory glassware
  'news': 'photo-1790127871388-f1f6e7c4a5c2', // Real vintage newspapers
  'music': 'photo-1727383196205-7205669078f7', // Music keyboard and headphones
  'gaming': 'photo-1643489069237-3548135218c8', // Neon-lit game controller
  'history': 'photo-1472173148041-00294f0814a2', // Antique library books
  'true-crime': 'photo-1762180980045-4d7c5a6c0fc9', // Magnifying glass detective still life
  'arts': 'photo-1735605918310-73ad27a5dd6b', // Art gallery
};

const _photoBase = 'https://images.unsplash.com/';

/// A calm neutral photo is better than a blank/broken tile if a new category
/// has been added to the database but has not yet received a curated cover.
const _fallbackPhotoId = 'photo-1472173148041-00294f0814a2';

/// Returns a consistent, cropped, lightweight **real photo** for a category.
///
/// Uses the backend slug, with a name fallback for older cached category rows.
/// Does not use generative AI or an unstable keyword-based image endpoint.
String categoryPhotoUrl(String slug, {String? name}) {
  final normalizedSlug = slug.trim().toLowerCase();
  final normalizedName = name?.trim().toLowerCase() ?? '';
  final photoId = categoryPhotoIds[normalizedSlug] ??
      categoryPhotoIds[normalizedName] ??
      _fallbackPhotoId;
  return '$_photoBase$photoId?auto=format&fit=crop&w=480&h=480&q=78';
}
