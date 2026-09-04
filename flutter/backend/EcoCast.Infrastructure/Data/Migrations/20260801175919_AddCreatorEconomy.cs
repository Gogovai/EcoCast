using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace EcoCast.Infrastructure.Data.Migrations
{
    /// <inheritdoc />
    public partial class AddCreatorEconomy : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.CreateTable(
                name: "coin_packages",
                schema: "public",
                columns: table => new
                {
                    Id = table.Column<Guid>(type: "uuid", nullable: false),
                    Name = table.Column<string>(type: "character varying(120)", maxLength: 120, nullable: false),
                    Description = table.Column<string>(type: "text", nullable: true),
                    CoinAmount = table.Column<int>(type: "integer", nullable: false),
                    PriceAmount = table.Column<decimal>(type: "numeric", nullable: false),
                    Currency = table.Column<string>(type: "character varying(8)", maxLength: 8, nullable: false),
                    Status = table.Column<string>(type: "character varying(30)", maxLength: 30, nullable: false),
                    SortOrder = table.Column<int>(type: "integer", nullable: false),
                    CreatedAt = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    UpdatedAt = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_coin_packages", x => x.Id);
                });

            migrationBuilder.CreateTable(
                name: "coins",
                schema: "public",
                columns: table => new
                {
                    Id = table.Column<Guid>(type: "uuid", nullable: false),
                    UserId = table.Column<Guid>(type: "uuid", nullable: false),
                    Balance = table.Column<int>(type: "integer", nullable: false),
                    TotalPurchased = table.Column<int>(type: "integer", nullable: false),
                    TotalSpent = table.Column<int>(type: "integer", nullable: false),
                    Currency = table.Column<string>(type: "text", nullable: false),
                    LastUpdatedAt = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    CreatedAt = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    UpdatedAt = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_coins", x => x.Id);
                });

            migrationBuilder.CreateTable(
                name: "creator_wallets",
                schema: "public",
                columns: table => new
                {
                    Id = table.Column<Guid>(type: "uuid", nullable: false),
                    CreatorId = table.Column<Guid>(type: "uuid", nullable: false),
                    AvailableBalance = table.Column<decimal>(type: "numeric", nullable: false),
                    PendingBalance = table.Column<decimal>(type: "numeric", nullable: false),
                    LifetimeEarnings = table.Column<decimal>(type: "numeric", nullable: false),
                    TodayEarnings = table.Column<decimal>(type: "numeric", nullable: false),
                    WeeklyEarnings = table.Column<decimal>(type: "numeric", nullable: false),
                    MonthlyEarnings = table.Column<decimal>(type: "numeric", nullable: false),
                    TotalGifts = table.Column<int>(type: "integer", nullable: false),
                    TopGift = table.Column<string>(type: "text", nullable: true),
                    CreatedAt = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    UpdatedAt = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_creator_wallets", x => x.Id);
                });

            migrationBuilder.CreateTable(
                name: "gift_catalog",
                schema: "public",
                columns: table => new
                {
                    Id = table.Column<Guid>(type: "uuid", nullable: false),
                    Name = table.Column<string>(type: "character varying(120)", maxLength: 120, nullable: false),
                    Description = table.Column<string>(type: "text", nullable: false),
                    Icon = table.Column<string>(type: "text", nullable: false),
                    Animation = table.Column<string>(type: "text", nullable: false),
                    CoinCost = table.Column<int>(type: "integer", nullable: false),
                    Rarity = table.Column<string>(type: "character varying(30)", maxLength: 30, nullable: false),
                    Category = table.Column<string>(type: "character varying(50)", maxLength: 50, nullable: false),
                    Status = table.Column<string>(type: "character varying(30)", maxLength: 30, nullable: false),
                    CreatedAt = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    UpdatedAt = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_gift_catalog", x => x.Id);
                });

            migrationBuilder.CreateTable(
                name: "gift_transactions",
                schema: "public",
                columns: table => new
                {
                    Id = table.Column<Guid>(type: "uuid", nullable: false),
                    FromUserId = table.Column<Guid>(type: "uuid", nullable: false),
                    CreatorId = table.Column<Guid>(type: "uuid", nullable: false),
                    GiftId = table.Column<Guid>(type: "uuid", nullable: false),
                    RoomId = table.Column<Guid>(type: "uuid", nullable: false),
                    CoinCost = table.Column<int>(type: "integer", nullable: false),
                    CreatorShare = table.Column<decimal>(type: "numeric", nullable: false),
                    PlatformShare = table.Column<decimal>(type: "numeric", nullable: false),
                    Status = table.Column<string>(type: "text", nullable: false),
                    CreatedAt = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    UpdatedAt = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_gift_transactions", x => x.Id);
                });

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
                name: "platform_revenue",
                schema: "public",
                columns: table => new
                {
                    Id = table.Column<Guid>(type: "uuid", nullable: false),
                    TransactionId = table.Column<Guid>(type: "uuid", nullable: false),
                    Amount = table.Column<decimal>(type: "numeric", nullable: false),
                    SourceType = table.Column<string>(type: "text", nullable: false),
                    CreatedAt = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    UpdatedAt = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_platform_revenue", x => x.Id);
                });

            migrationBuilder.CreateTable(
                name: "wallet_transactions",
                schema: "public",
                columns: table => new
                {
                    Id = table.Column<Guid>(type: "uuid", nullable: false),
                    WalletId = table.Column<Guid>(type: "uuid", nullable: false),
                    ActorId = table.Column<Guid>(type: "uuid", nullable: false),
                    TransactionType = table.Column<string>(type: "text", nullable: false),
                    Amount = table.Column<decimal>(type: "numeric", nullable: false),
                    Description = table.Column<string>(type: "text", nullable: false),
                    Status = table.Column<string>(type: "text", nullable: false),
                    CreatedAt = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    UpdatedAt = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_wallet_transactions", x => x.Id);
                });

            migrationBuilder.CreateTable(
                name: "withdrawals",
                schema: "public",
                columns: table => new
                {
                    Id = table.Column<Guid>(type: "uuid", nullable: false),
                    CreatorId = table.Column<Guid>(type: "uuid", nullable: false),
                    WalletId = table.Column<Guid>(type: "uuid", nullable: false),
                    Amount = table.Column<decimal>(type: "numeric", nullable: false),
                    Status = table.Column<string>(type: "text", nullable: false),
                    Note = table.Column<string>(type: "text", nullable: true),
                    ReviewedAt = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true),
                    ReviewNote = table.Column<string>(type: "text", nullable: true),
                    CreatedAt = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    UpdatedAt = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_withdrawals", x => x.Id);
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
                    DeletedAt = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true),
                    CreatedAt = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    UpdatedAt = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true)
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

            migrationBuilder.CreateIndex(
                name: "IX_coin_packages_Status",
                schema: "public",
                table: "coin_packages",
                column: "Status");

            migrationBuilder.CreateIndex(
                name: "IX_coins_UserId",
                schema: "public",
                table: "coins",
                column: "UserId",
                unique: true);

            migrationBuilder.CreateIndex(
                name: "IX_creator_wallets_CreatorId",
                schema: "public",
                table: "creator_wallets",
                column: "CreatorId",
                unique: true);

            migrationBuilder.CreateIndex(
                name: "IX_gift_catalog_Status_Category",
                schema: "public",
                table: "gift_catalog",
                columns: new[] { "Status", "Category" });

            migrationBuilder.CreateIndex(
                name: "IX_gift_transactions_CreatorId",
                schema: "public",
                table: "gift_transactions",
                column: "CreatorId");

            migrationBuilder.CreateIndex(
                name: "IX_gift_transactions_RoomId",
                schema: "public",
                table: "gift_transactions",
                column: "RoomId");

            migrationBuilder.CreateIndex(
                name: "IX_gift_transactions_Status",
                schema: "public",
                table: "gift_transactions",
                column: "Status");

            migrationBuilder.CreateIndex(
                name: "IX_live_audio_rooms_CreatedAt",
                schema: "public",
                table: "live_audio_rooms",
                column: "CreatedAt");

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
                name: "IX_live_room_members_RoomId",
                schema: "public",
                table: "live_room_members",
                column: "RoomId");

            migrationBuilder.CreateIndex(
                name: "IX_live_room_members_RoomId_UserId_LeftAt",
                schema: "public",
                table: "live_room_members",
                columns: new[] { "RoomId", "UserId", "LeftAt" });

            migrationBuilder.CreateIndex(
                name: "IX_live_room_members_UserId",
                schema: "public",
                table: "live_room_members",
                column: "UserId");

            migrationBuilder.CreateIndex(
                name: "IX_live_room_messages_CreatedAt",
                schema: "public",
                table: "live_room_messages",
                column: "CreatedAt");

            migrationBuilder.CreateIndex(
                name: "IX_live_room_messages_RoomId",
                schema: "public",
                table: "live_room_messages",
                column: "RoomId");

            migrationBuilder.CreateIndex(
                name: "IX_live_room_messages_UserId",
                schema: "public",
                table: "live_room_messages",
                column: "UserId");

            migrationBuilder.CreateIndex(
                name: "IX_live_room_presence_LastSeen",
                schema: "public",
                table: "live_room_presence",
                column: "LastSeen");

            migrationBuilder.CreateIndex(
                name: "IX_live_room_presence_RoomId",
                schema: "public",
                table: "live_room_presence",
                column: "RoomId");

            migrationBuilder.CreateIndex(
                name: "IX_live_room_presence_UserId",
                schema: "public",
                table: "live_room_presence",
                column: "UserId");

            migrationBuilder.CreateIndex(
                name: "IX_live_room_reactions_CreatedAt",
                schema: "public",
                table: "live_room_reactions",
                column: "CreatedAt");

            migrationBuilder.CreateIndex(
                name: "IX_live_room_reactions_RoomId",
                schema: "public",
                table: "live_room_reactions",
                column: "RoomId");

            migrationBuilder.CreateIndex(
                name: "IX_live_room_reactions_UserId",
                schema: "public",
                table: "live_room_reactions",
                column: "UserId");

            migrationBuilder.CreateIndex(
                name: "IX_platform_revenue_TransactionId",
                schema: "public",
                table: "platform_revenue",
                column: "TransactionId",
                unique: true);

            migrationBuilder.CreateIndex(
                name: "IX_wallet_transactions_TransactionType",
                schema: "public",
                table: "wallet_transactions",
                column: "TransactionType");

            migrationBuilder.CreateIndex(
                name: "IX_wallet_transactions_WalletId",
                schema: "public",
                table: "wallet_transactions",
                column: "WalletId");

            migrationBuilder.CreateIndex(
                name: "IX_withdrawals_CreatorId",
                schema: "public",
                table: "withdrawals",
                column: "CreatorId");

            migrationBuilder.CreateIndex(
                name: "IX_withdrawals_Status",
                schema: "public",
                table: "withdrawals",
                column: "Status");
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropTable(
                name: "coin_packages",
                schema: "public");

            migrationBuilder.DropTable(
                name: "coins",
                schema: "public");

            migrationBuilder.DropTable(
                name: "creator_wallets",
                schema: "public");

            migrationBuilder.DropTable(
                name: "gift_catalog",
                schema: "public");

            migrationBuilder.DropTable(
                name: "gift_transactions",
                schema: "public");

            migrationBuilder.DropTable(
                name: "live_room_analytics",
                schema: "public");

            migrationBuilder.DropTable(
                name: "live_room_members",
                schema: "public");

            migrationBuilder.DropTable(
                name: "live_room_messages",
                schema: "public");

            migrationBuilder.DropTable(
                name: "live_room_presence",
                schema: "public");

            migrationBuilder.DropTable(
                name: "live_room_reactions",
                schema: "public");

            migrationBuilder.DropTable(
                name: "platform_revenue",
                schema: "public");

            migrationBuilder.DropTable(
                name: "wallet_transactions",
                schema: "public");

            migrationBuilder.DropTable(
                name: "withdrawals",
                schema: "public");

            migrationBuilder.DropTable(
                name: "live_audio_rooms",
                schema: "public");
        }
    }
}
