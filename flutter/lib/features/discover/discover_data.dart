import 'discover_models.dart';

// ═══════════════════════════════════════════════════════════════════
// Temporary mock data for the Discover screen.
//
// Mirrors the React source of truth (`src/App.tsx` — CATEGORIES, the
// Discover trending topics, and the grid filtering) and extends it with
// the mock "Featured Collections" section. No APIs are connected yet;
// these constants are replaced by real repositories when data lands.
// ═══════════════════════════════════════════════════════════════════

/// React `CATEGORIES` — the filter-chip row.
const List<String> discoverCategories = [
  'All',
  'Technology',
  'Business',
  'Health',
  'Comedy',
  'Science',
  'Finance',
  'Music',
  'Sports',
  'News',
  'Education',
  'Gaming',
];

/// Mock backend categories (Sprint 3 replaces the hard-coded chip list
/// with the DB `categories` table via [PodcastRepository.getDiscoverCategories]).
const List<DiscoverCategory> mockDiscoverCategories = [
  DiscoverCategory(
    slug: 'technology',
    name: 'Technology',
    description: 'AI, gadgets and the future of the web',
    icon: 'memory_rounded',
    colorHex: '#6366F1',
    podcastCount: 12,
  ),
  DiscoverCategory(
    slug: 'business',
    name: 'Business',
    description: 'Startups, leadership and money moves',
    icon: 'business_center_rounded',
    colorHex: '#F59E0B',
    podcastCount: 8,
  ),
  DiscoverCategory(
    slug: 'health',
    name: 'Health',
    description: 'Wellness, fitness and mental clarity',
    icon: 'favorite_rounded',
    colorHex: '#F97316',
    podcastCount: 10,
  ),
  DiscoverCategory(
    slug: 'finance',
    name: 'Finance',
    description: 'Investing, saving and building wealth',
    icon: 'attach_money_rounded',
    colorHex: '#10B981',
    podcastCount: 6,
  ),
  DiscoverCategory(
    slug: 'comedy',
    name: 'Comedy',
    description: 'Laughs, sketches and late-night energy',
    icon: 'theater_comedy_rounded',
    colorHex: '#EAB308',
    podcastCount: 9,
  ),
  DiscoverCategory(
    slug: 'faith',
    name: 'Faith',
    description: 'Spirituality, belief and purpose',
    icon: 'church_rounded',
    colorHex: '#A78BFA',
    podcastCount: 4,
  ),
];

/// Mock trending hashtags (Sprint 3 replaces the hard-coded topic pills with
/// the DB `hashtags` table via [PodcastRepository.getTrendingHashtags]).
const List<DiscoverHashtag> mockDiscoverHashtags = [
  DiscoverHashtag(tag: 'AIRevolution', usageCount: 214, trendingScore: 98),
  DiscoverHashtag(tag: 'MindfulLiving', usageCount: 187, trendingScore: 91),
  DiscoverHashtag(tag: 'StartupLife', usageCount: 156, trendingScore: 84),
  DiscoverHashtag(tag: 'FinanceTips', usageCount: 143, trendingScore: 79),
  DiscoverHashtag(tag: 'ComedyGold', usageCount: 121, trendingScore: 72),
  DiscoverHashtag(tag: 'SpaceExploration', usageCount: 98, trendingScore: 65),
];

/// Mock featured collections (Sprint 3 replaces these with the DB
/// `featured_collections` table via [PodcastRepository.getFeaturedCollections]).
const List<FeaturedCollection> mockFeaturedCollections = [
  FeaturedCollection(
    slug: 'editor-picks',
    title: 'Editor Picks',
    description: 'Hand-curated shows our editors are loving right now',
    accentHex: '#6366F1',
    collectionType: 'editor_picks',
  ),
  FeaturedCollection(
    slug: 'trending-this-week',
    title: 'Trending This Week',
    description: 'The fastest-rising podcasts across the platform',
    accentHex: '#10B981',
    collectionType: 'trending_week',
  ),
  FeaturedCollection(
    slug: 'new-releases',
    title: 'New Releases',
    description: 'Fresh episodes and brand-new shows',
    accentHex: '#F59E0B',
    collectionType: 'new_releases',
  ),
  FeaturedCollection(
    slug: 'faith-picks',
    title: 'Faith Picks',
    description: 'Faith, belief and purpose',
    accentHex: '#A78BFA',
    collectionType: 'category',
    category: 'Faith',
  ),
];

