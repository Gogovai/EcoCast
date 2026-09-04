using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace EcoCast.Infrastructure.Data.Migrations;

public partial class AddLiveAudioFoundation : Migration
{
    protected override void Up(MigrationBuilder migrationBuilder)
    {
        migrationBuilder.CreateTable(
            name: "live_audio_rooms",
            schema: "public",
            columns: table => new
            {
                Id = table.Column<Guid>(type: "uuid", nullable: false),
                HostCreatorId = table.Column<Guid>(type: "uuid", nullable: false),
                Title = table.Column<string>(type: "character varying(140)", maxLength: 140, nullable: false),
                Description = table.Column<string>(type: "character varying(2000)", maxLength: 2000, nullable: true),
                Category = table.Column<string>(type: "character varying(100)", maxLength: 100, nullable: false),
                Language = table.Column<string>(type: "character varying(20)", maxLength: 20, nullable: false),
                CoverImageUrl = table.Column<string>(type: "character varying(2048)", maxLength: 2048, nullable: true),
                Status = table.Column<string>(type: "character varying(20)", maxLength: 20, nullable: false),
                IsRecording = table.Column<bool>(type: "boolean", nullable: false),
                SaveAsPodcast = table.Column<bool>(type: "boolean", nullable: false),
                ListenerCount = table.Column<int>(type: "integer", nullable: false),
                ReactionCount = table.Column<int>(type: "integer", nullable: false),
                GiftCount = table.Column<int>(type: "integer", nullable: false),
                SpeakerCount = table.Column<int>(type: "integer", nullable: false),
                StartedAt = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true),
                EndedAt = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true),
                CreatedAt = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                UpdatedAt = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true)
            },
            constraints: table =>
            {
                table.PrimaryKey("PK_live_audio_rooms", x => x.Id);
                table.ForeignKey(
                    name: "FK_live_audio_rooms_users_HostCreatorId",
                    column: x => x.HostCreatorId,
                    principalSchema: "public",
                    principalTable: "users",
                    principalColumn: "Id",
                    onDelete: ReferentialAction.Cascade);
            });

        migrationBuilder.CreateTable(
            name: "live_room_members",
            schema: "public",
            columns: table => new
            {
                Id = table.Column<Guid>(type: "uuid", nullable: false),
                RoomId = table.Column<Guid>(type: "uuid", nullable: false),
                UserId = table.Column<Guid>(type: "uuid", nullable: false),
                Role = table.Column<string>(type: "character varying(20)", maxLength: 20, nullable: false),
                JoinedAt = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                LeftAt = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true),
                IsMuted = table.Column<bool>(type: "boolean", nullable: false),
                CreatedAt = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                UpdatedAt = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true)
            },
            constraints: table =>
            {
                table.PrimaryKey("PK_live_room_members", x => x.Id);
                table.ForeignKey(
                    name: "FK_live_room_members_live_audio_rooms_RoomId",
                    column: x => x.RoomId,
                    principalSchema: "public",
                    principalTable: "live_audio_rooms",
                    principalColumn: "Id",
                    onDelete: ReferentialAction.Cascade);
                table.ForeignKey(
                    name: "FK_live_room_members_users_UserId",
                    column: x => x.UserId,
                    principalSchema: "public",
                    principalTable: "users",
                    principalColumn: "Id",
                    onDelete: ReferentialAction.Cascade);
            });

        migrationBuilder.CreateTable(
            name: "live_room_messages",
            schema: "public",
            columns: table => new
            {
                Id = table.Column<Guid>(type: "uuid", nullable: false),
                RoomId = table.Column<Guid>(type: "uuid", nullable: false),
                UserId = table.Column<Guid>(type: "uuid", nullable: false),
                Message = table.Column<string>(type: "character varying(2000)", maxLength: 2000, nullable: false),
                MessageType = table.Column<string>(type: "character varying(20)", maxLength: 20, nullable: false),
                CreatedAt = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                UpdatedAt = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true),
                DeletedAt = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true)
            },
            constraints: table =>
            {
                table.PrimaryKey("PK_live_room_messages", x => x.Id);
                table.ForeignKey(
                    name: "FK_live_room_messages_live_audio_rooms_RoomId",
                    column: x => x.RoomId,
                    principalSchema: "public",
                    principalTable: "live_audio_rooms",
                    principalColumn: "Id",
                    onDelete: ReferentialAction.Cascade);
                table.ForeignKey(
                    name: "FK_live_room_messages_users_UserId",
                    column: x => x.UserId,
                    principalSchema: "public",
                    principalTable: "users",
                    principalColumn: "Id",
                    onDelete: ReferentialAction.Cascade);
            });

        migrationBuilder.CreateIndex(
            name: "IX_live_audio_rooms_HostCreatorId",
            schema: "public",
            table: "live_audio_rooms",
            column: "HostCreatorId");

        migrationBuilder.CreateIndex(
            name: "IX_live_audio_rooms_Status",
            schema: "public",
            table: "live_audio_rooms",
            column: "Status");

        migrationBuilder.CreateIndex(
            name: "IX_live_audio_rooms_CreatedAt",
            schema: "public",
            table: "live_audio_rooms",
            column: "CreatedAt");

        migrationBuilder.CreateIndex(
            name: "IX_live_room_members_RoomId_UserId_LeftAt",
            schema: "public",
            table: "live_room_members",
            columns: new[] { "RoomId", "UserId", "LeftAt" });

        migrationBuilder.CreateIndex(
            name: "IX_live_room_members_RoomId",
            schema: "public",
            table: "live_room_members",
            column: "RoomId");

        migrationBuilder.CreateIndex(
            name: "IX_live_room_members_UserId",
            schema: "public",
            table: "live_room_members",
            column: "UserId");

        migrationBuilder.CreateIndex(
            name: "IX_live_room_messages_RoomId",
            schema: "public",
            table: "live_room_messages",
            column: "RoomId");

        migrationBuilder.CreateIndex(
            name: "IX_live_room_messages_CreatedAt",
            schema: "public",
            table: "live_room_messages",
            column: "CreatedAt");
    }

    protected override void Down(MigrationBuilder migrationBuilder)
    {
        migrationBuilder.DropTable(name: "live_room_messages", schema: "public");
        migrationBuilder.DropTable(name: "live_room_members", schema: "public");
        migrationBuilder.DropTable(name: "live_audio_rooms", schema: "public");
    }
}
