using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace EcoCast.Infrastructure.Data.Migrations;

public partial class AddLiveEngagementRealtime : Migration
{
    protected override void Up(MigrationBuilder migrationBuilder)
    {
        migrationBuilder.CreateTable(
            name: "live_room_reactions",
            schema: "public",
            columns: table => new
            {
                Id = table.Column<Guid>(type: "uuid", nullable: false),
                RoomId = table.Column<Guid>(type: "uuid", nullable: false),
                UserId = table.Column<Guid>(type: "uuid", nullable: false),
                ReactionType = table.Column<string>(type: "character varying(40)", maxLength: 40, nullable: false),
                CreatedAt = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false)
            },
            constraints: table =>
            {
                table.PrimaryKey("PK_live_room_reactions", x => x.Id);
                table.ForeignKey(
                    name: "FK_live_room_reactions_live_audio_rooms_RoomId",
                    column: x => x.RoomId,
                    principalSchema: "public",
                    principalTable: "live_audio_rooms",
                    principalColumn: "Id",
                    onDelete: ReferentialAction.Cascade);
                table.ForeignKey(
                    name: "FK_live_room_reactions_users_UserId",
                    column: x => x.UserId,
                    principalSchema: "public",
                    principalTable: "users",
                    principalColumn: "Id",
                    onDelete: ReferentialAction.Cascade);
            });

        migrationBuilder.CreateTable(
            name: "live_room_analytics",
            schema: "public",
            columns: table => new
            {
                RoomId = table.Column<Guid>(type: "uuid", nullable: false),
                PeakListeners = table.Column<int>(type: "integer", nullable: false),
                CurrentListeners = table.Column<int>(type: "integer", nullable: false),
                TotalReactions = table.Column<int>(type: "integer", nullable: false),
                TotalMessages = table.Column<int>(type: "integer", nullable: false),
                TotalShares = table.Column<int>(type: "integer", nullable: false),
                NewFollowers = table.Column<int>(type: "integer", nullable: false),
                AverageWatchTime = table.Column<double>(type: "double precision", nullable: false),
                RoomDuration = table.Column<double>(type: "double precision", nullable: false),
                EngagementScore = table.Column<double>(type: "double precision", precision: 12, scale: 2, nullable: false),
                UpdatedAt = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false)
            },
            constraints: table =>
            {
                table.PrimaryKey("PK_live_room_analytics", x => x.RoomId);
                table.ForeignKey(
                    name: "FK_live_room_analytics_live_audio_rooms_RoomId",
                    column: x => x.RoomId,
                    principalSchema: "public",
                    principalTable: "live_audio_rooms",
                    principalColumn: "Id",
                    onDelete: ReferentialAction.Cascade);
            });

        migrationBuilder.CreateTable(
            name: "live_room_presence",
            schema: "public",
            columns: table => new
            {
                RoomId = table.Column<Guid>(type: "uuid", nullable: false),
                UserId = table.Column<Guid>(type: "uuid", nullable: false),
                Status = table.Column<string>(type: "character varying(20)", maxLength: 20, nullable: false),
                Role = table.Column<string>(type: "character varying(20)", maxLength: 20, nullable: false),
                JoinedAt = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                LastSeen = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false)
            },
            constraints: table =>
            {
                table.PrimaryKey("PK_live_room_presence", x => new { x.RoomId, x.UserId });
                table.ForeignKey(
                    name: "FK_live_room_presence_live_audio_rooms_RoomId",
                    column: x => x.RoomId,
                    principalSchema: "public",
                    principalTable: "live_audio_rooms",
                    principalColumn: "Id",
                    onDelete: ReferentialAction.Cascade);
                table.ForeignKey(
                    name: "FK_live_room_presence_users_UserId",
                    column: x => x.UserId,
                    principalSchema: "public",
                    principalTable: "users",
                    principalColumn: "Id",
                    onDelete: ReferentialAction.Cascade);
            });

        migrationBuilder.CreateIndex(
            name: "IX_live_room_reactions_RoomId",
            schema: "public",
            table: "live_room_reactions",
            column: "RoomId");

        migrationBuilder.CreateIndex(
            name: "IX_live_room_reactions_CreatedAt",
            schema: "public",
            table: "live_room_reactions",
            column: "CreatedAt");

        migrationBuilder.CreateIndex(
            name: "IX_live_room_presence_RoomId",
            schema: "public",
            table: "live_room_presence",
            column: "RoomId");

        migrationBuilder.CreateIndex(
            name: "IX_live_room_presence_LastSeen",
            schema: "public",
            table: "live_room_presence",
            column: "LastSeen");
    }

    protected override void Down(MigrationBuilder migrationBuilder)
    {
        migrationBuilder.DropTable(name: "live_room_presence", schema: "public");
        migrationBuilder.DropTable(name: "live_room_analytics", schema: "public");
        migrationBuilder.DropTable(name: "live_room_reactions", schema: "public");
    }
}
