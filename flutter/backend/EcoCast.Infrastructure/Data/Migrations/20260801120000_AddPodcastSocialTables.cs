using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace EcoCast.Infrastructure.Data.Migrations;

public partial class AddPodcastSocialTables : Migration
{
    protected override void Up(MigrationBuilder migrationBuilder)
    {
        migrationBuilder.CreateTable(
            name: "podcast_likes",
            schema: "public",
            columns: table => new
            {
                Id = table.Column<Guid>(type: "uuid", nullable: false),
                PodcastId = table.Column<Guid>(type: "uuid", nullable: false),
                UserId = table.Column<Guid>(type: "uuid", nullable: false),
                CreatedAt = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                UpdatedAt = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true)
            },
            constraints: table =>
            {
                table.PrimaryKey("PK_podcast_likes", x => x.Id);
                table.ForeignKey(
                    name: "FK_podcast_likes_podcasts_PodcastId",
                    column: x => x.PodcastId,
                    principalSchema: "public",
                    principalTable: "podcasts",
                    principalColumn: "Id",
                    onDelete: ReferentialAction.Cascade);
            });

        migrationBuilder.CreateTable(
            name: "podcast_comments",
            schema: "public",
            columns: table => new
            {
                Id = table.Column<Guid>(type: "uuid", nullable: false),
                PodcastId = table.Column<Guid>(type: "uuid", nullable: false),
                UserId = table.Column<Guid>(type: "uuid", nullable: false),
                Text = table.Column<string>(type: "character varying(2000)", maxLength: 2000, nullable: false),
                CreatedAt = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                UpdatedAt = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true)
            },
            constraints: table =>
            {
                table.PrimaryKey("PK_podcast_comments", x => x.Id);
                table.ForeignKey(
                    name: "FK_podcast_comments_podcasts_PodcastId",
                    column: x => x.PodcastId,
                    principalSchema: "public",
                    principalTable: "podcasts",
                    principalColumn: "Id",
                    onDelete: ReferentialAction.Cascade);
            });

        migrationBuilder.CreateTable(
            name: "podcast_follows",
            schema: "public",
            columns: table => new
            {
                Id = table.Column<Guid>(type: "uuid", nullable: false),
                PodcastId = table.Column<Guid>(type: "uuid", nullable: false),
                UserId = table.Column<Guid>(type: "uuid", nullable: false),
                CreatedAt = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                UpdatedAt = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true)
            },
            constraints: table =>
            {
                table.PrimaryKey("PK_podcast_follows", x => x.Id);
                table.ForeignKey(
                    name: "FK_podcast_follows_podcasts_PodcastId",
                    column: x => x.PodcastId,
                    principalSchema: "public",
                    principalTable: "podcasts",
                    principalColumn: "Id",
                    onDelete: ReferentialAction.Cascade);
            });

        migrationBuilder.CreateIndex(
            name: "IX_podcast_likes_PodcastId_UserId",
            schema: "public",
            table: "podcast_likes",
            columns: new[] { "PodcastId", "UserId" },
            unique: true);

        migrationBuilder.CreateIndex(
            name: "IX_podcast_comments_PodcastId",
            schema: "public",
            table: "podcast_comments",
            columns: new[] { "PodcastId" });

        migrationBuilder.CreateIndex(
            name: "IX_podcast_follows_PodcastId_UserId",
            schema: "public",
            table: "podcast_follows",
            columns: new[] { "PodcastId", "UserId" },
            unique: true);
    }

    protected override void Down(MigrationBuilder migrationBuilder)
    {
        migrationBuilder.DropTable(name: "podcast_follows", schema: "public");
        migrationBuilder.DropTable(name: "podcast_comments", schema: "public");
        migrationBuilder.DropTable(name: "podcast_likes", schema: "public");
    }
}
