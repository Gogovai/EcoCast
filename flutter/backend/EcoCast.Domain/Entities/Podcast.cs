namespace EcoCast.Domain.Entities;

public sealed class Podcast : BaseEntity
{
    private Podcast()
    {
    }

    public Podcast(
        Guid creatorId,
        string title,
        string? description,
        string category,
        string language,
        string? country,
        string? coverImageUrl,
        string? bannerImageUrl,
        bool isPublic)
    {
        CreatorId = creatorId;
        Title = title;
        Description = description;
        Category = category;
        Language = language;
        Country = country;
        CoverImageUrl = coverImageUrl;
        BannerImageUrl = bannerImageUrl;
        IsPublic = isPublic;
    }

    public Guid CreatorId { get; private set; }
    public string Title { get; private set; } = string.Empty;
    public string? Description { get; private set; }
    public string Category { get; private set; } = string.Empty;
    public string Language { get; private set; } = string.Empty;
    public string? Country { get; private set; }
    public string? CoverImageUrl { get; private set; }
    public string? BannerImageUrl { get; private set; }
    public bool IsPublic { get; private set; }
    public bool IsVerified { get; private set; }
    public int FollowersCount { get; private set; }
    public int EpisodeCount { get; private set; }
    public long TotalPlays { get; private set; }

    public User Creator { get; private set; } = null!;
    public ICollection<Episode> Episodes { get; private set; } = new List<Episode>();

    public void UpdateDetails(
        string title,
        string? description,
        string category,
        string language,
        string? country,
        string? coverImageUrl,
        string? bannerImageUrl,
        bool isPublic)
    {
        Title = title;
        Description = description;
        Category = category;
        Language = language;
        Country = country;
        CoverImageUrl = coverImageUrl;
        BannerImageUrl = bannerImageUrl;
        IsPublic = isPublic;
        UpdatedAt = DateTimeOffset.UtcNow;
    }
}
