# EcoCast Discover — Real Category Photography

**Updated:** 2026-11-08  
**Scope:** Browse categories cards in `flutter/lib/screens/discover_screen.dart`.

All 15 currently configured Supabase Discover categories receive individual **real photographic images**, not AI-generated graphics, via a centralized map in `flutter/lib/features/discover/category_photography.dart`. The cards retain their original aspect ratio, tap destinations, podcast counts and responsive layout. Fixed image URLs avoid randomized/repeating images across reloads.

## Source and permissions

Source: [Unsplash free photo license](https://unsplash.com/license). This license permits use in commercial app interfaces without mandatory attribution. Photography is displayed as category decoration, not repackaged as a photo library; there is no sale or redistribution of the images as standalone assets. Direct CDN sources are listed below for traceability. We selected photographed objects, rooms and scenes where possible to minimize portrait/model and brand-publicity issues. The photography selection was made using actual Unsplash imagery, **not image generation**.

| Category | Backend slug | Photographic subject | Original Unsplash image URL |
|---|---|---|---|
| Technology | `technology` | Photographic circuit-board detail | [View photo](https://images.unsplash.com/photo-1518770660439-4636190af475) |
| Business | `business` | Bright modern boardroom | [View photo](https://images.unsplash.com/photo-1497366811353-6870744d04b2) |
| Health | `health` | Medical stethoscope | [View photo](https://images.unsplash.com/photo-1655913197692-012897652d13) |
| Finance | `finance` | Financial trading charts | [View photo](https://images.unsplash.com/photo-1611974789855-9c2a0a7236a3) |
| Education | `education` | Books and learning materials | [View photo](https://images.unsplash.com/photo-1503676260728-1c00da094a0b) |
| Faith | `faith` | Natural-light church interior | [View photo](https://images.unsplash.com/photo-1519491050282-cf00c82424b4) |
| Comedy | `comedy` | Live stage microphone | [View photo](https://images.unsplash.com/photo-1747933891351-4c98829866b9) |
| Sports | `sports` | Athlete on running track | [View photo](https://images.unsplash.com/photo-1461896836934-ffe607ba8211) |
| Science | `science` | Laboratory glassware | [View photo](https://images.unsplash.com/photo-1532094349884-543bc11b234d) |
| News | `news` | Printed newspaper sheets | [View photo](https://images.unsplash.com/photo-1790127871388-f1f6e7c4a5c2) |
| Music | `music` | Keyboard and headphones | [View photo](https://images.unsplash.com/photo-1727383196205-7205669078f7) |
| Gaming | `gaming` | Game controller with neon lighting | [View photo](https://images.unsplash.com/photo-1643489069237-3548135218c8) |
| History | `history` | Antique leather-bound books | [View photo](https://images.unsplash.com/photo-1472173148041-00294f0814a2) |
| True Crime | `true-crime` | Investigative magnifying glass | [View photo](https://images.unsplash.com/photo-1762180980045-4d7c5a6c0fc9) |
| Arts & Culture | `arts` | Museum gallery paintings | [View photo](https://images.unsplash.com/photo-1735605918310-73ad27a5dd6b) |

App image URLs request a 480 × 480 crop and modern format (`auto=format&fit=crop&w=480&h=480&q=78`) to control bandwidth. Any category introduced in the backend without a mapped photograph uses the neutral History books photograph until a new licensed source is curated. Network-loading behavior still uses the existing `AppNetworkImage` fallback.

## Validation

- `flutter test test/discover_category_photography_test.dart` checks photo coverage for all 15 current categories, uniqueness, slug/name compatibility and fallback.
- `flutter analyze`; full `flutter test`; `flutter build web --release`; and visual browser check at common phone/tablet/desktop widths.
- The changes were committed to draft PR #77; no local Flutter analyzer/test/build execution or live Vercel deployment was performed from this conversation. They require the owner's existing VS Code gate before merging.

## Maintenance

When the public `categories` table gains new slugs, add appropriately licensed real imagery to the map and the test; preserve a deterministic non-AI photographic fallback for unknown categories. Avoid random keyword-photo services or generated illustrations.
