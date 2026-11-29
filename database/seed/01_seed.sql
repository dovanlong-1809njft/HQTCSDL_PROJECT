/* =====================================================================
   database/seed/01_seed.sql
   Dữ liệu mẫu mở rộng (Large Test Seed) cho toàn bộ 23 bảng FamilyConnect
   =====================================================================
   Chạy SAU CÙNG, khi toàn bộ script trong database/schema/, views/,
   procedures/, triggers/ đã hoàn tất.

   Điểm nâng cấp so với bản seed gốc:
     1. Giữ nguyên toàn bộ GUID và bản ghi cốt lõi của bản gốc để tương
        thích 100% với các bài kiểm thử tự động & kịch bản TC-01..TC-22.
     2. Mở rộng quy mô đủ lớn để kiểm thử phân trang (Pagination), bộ lọc
        Danh bạ, Cây gia phả 4 thế hệ, đa gia đình (RBAC), AI RAG, AI giải
        thích vai vế (trực hệ, bàng hệ, anh em họ, dâu rể), bảng xếp hạng
        đồng hạng (DENSE_RANK), báo cáo vi phạm & hộp thư thông báo.
     3. Thay thế toàn bộ đường dẫn ảnh/tài liệu giả (/media/...) bằng URL
        HTTPS công khai hợp lệ (Picsum Photos & PDF mẫu chuẩn), tương thích
        đồng thời với Community.jsx, Events.jsx, Heritage.jsx và Mobile App.

   Quy ước GUID cố định (script chạy lại nhiều lần an toàn - idempotent):
     11111111  core.Users (14)            22222222  core.Families (2)
     33333333  core.Branches (5)          44444444  genealogy.Members (22)
     45555555  genealogy.Educations (14)  46666666  genealogy.WorkHistories (18)
     55555555  genealogy.ParentChild (24) 66666666  genealogy.Marriages (8)
     77777777  community.Posts (15)       88888888  community.Comments (24)
     99999999  community.Reactions (32)   AAAAAAAA  community.Events (10)
     BBBBBBBB  EventParticipants (28)     CCCCCCCC  reports.AuditLog (10)
     DDDDDDDD  MemberVerifications (4)    EEEEEEEE  heritage.Items (16)
     F0000003  community.PostMedia (12)   F0000004  community.EventReminders (6)
     F0000005  EventGalleries (10)        F0000006  heritage.Honors (10)
     F0000007  ReportedContents (3)       F0000008  community.Notifications (8)

   Tài khoản demo sau khi chạy (mật khẩu qua lifespan backend: 12345678):
     - Admin:       truong@example.invalid (Họ Nguyễn Văn)
     - Trưởng chi:  phuc@example.invalid   (Họ Nguyễn Văn - Chi thứ)
     - Trưởng họ:   tuan@example.invalid   (Họ Lê Minh - Nam Định)
     - Thành viên:  mai@example.invalid, hung@example.invalid,
                    hoa@example.invalid, minh@example.invalid,
                    thao@example.invalid, nam@example.invalid,
                    an@example.invalid, ha@example.invalid
     - Guest:       khanh@example.invalid (có yêu cầu pending sẵn để duyệt),
                    linh@example.invalid  (chưa liên kết để test tìm hồ sơ)
     - Bị khóa:     lan@example.invalid   (IsActive = 0)

   Nếu chạy trong SSMS: bật SQLCMD Mode và thêm
   :setvar DB_NAME "FamilyConnect"  ở đầu file.
   ===================================================================== */

USE [$(DB_NAME)];
GO

SET XACT_ABORT ON;
SET NOCOUNT ON;
GO

/* ---------------------------------------------------------------------
   1. Kiểm tra đủ các bảng cốt lõi trước khi chèn
   --------------------------------------------------------------------- */

DECLARE @missing NVARCHAR(MAX) = N'';

IF OBJECT_ID(N'core.Users',                  N'U') IS NULL SET @missing += N'core.Users, ';
IF OBJECT_ID(N'core.Families',               N'U') IS NULL SET @missing += N'core.Families, ';
IF OBJECT_ID(N'core.Branches',               N'U') IS NULL SET @missing += N'core.Branches, ';
IF OBJECT_ID(N'core.MemberVerifications',    N'U') IS NULL SET @missing += N'core.MemberVerifications, ';
IF OBJECT_ID(N'core.SystemConfigs',          N'U') IS NULL SET @missing += N'core.SystemConfigs, ';
IF OBJECT_ID(N'genealogy.Members',           N'U') IS NULL SET @missing += N'genealogy.Members, ';
IF OBJECT_ID(N'genealogy.ParentChild',       N'U') IS NULL SET @missing += N'genealogy.ParentChild, ';
IF OBJECT_ID(N'genealogy.Marriages',         N'U') IS NULL SET @missing += N'genealogy.Marriages, ';
IF OBJECT_ID(N'genealogy.Educations',        N'U') IS NULL SET @missing += N'genealogy.Educations, ';
IF OBJECT_ID(N'genealogy.WorkHistories',     N'U') IS NULL SET @missing += N'genealogy.WorkHistories, ';
IF OBJECT_ID(N'community.Posts',             N'U') IS NULL SET @missing += N'community.Posts, ';
IF OBJECT_ID(N'community.PostMedia',         N'U') IS NULL SET @missing += N'community.PostMedia, ';
IF OBJECT_ID(N'community.Comments',          N'U') IS NULL SET @missing += N'community.Comments, ';
IF OBJECT_ID(N'community.Reactions',         N'U') IS NULL SET @missing += N'community.Reactions, ';
IF OBJECT_ID(N'community.ReportedContents',  N'U') IS NULL SET @missing += N'community.ReportedContents, ';
IF OBJECT_ID(N'community.Events',            N'U') IS NULL SET @missing += N'community.Events, ';
IF OBJECT_ID(N'community.EventParticipants', N'U') IS NULL SET @missing += N'community.EventParticipants, ';
IF OBJECT_ID(N'community.EventReminders',    N'U') IS NULL SET @missing += N'community.EventReminders, ';
IF OBJECT_ID(N'community.EventGalleries',    N'U') IS NULL SET @missing += N'community.EventGalleries, ';
IF OBJECT_ID(N'reports.AuditLog',            N'U') IS NULL SET @missing += N'reports.AuditLog, ';
IF OBJECT_ID(N'heritage.Items',              N'U') IS NULL SET @missing += N'heritage.Items, ';
IF OBJECT_ID(N'heritage.Honors',             N'U') IS NULL SET @missing += N'heritage.Honors, ';

IF LEN(@missing) > 0
BEGIN
    DECLARE @msg NVARCHAR(2000) =
        N'Chua chay duoc seed. Cac bang sau chua ton tai: '
        + LEFT(@missing, LEN(@missing) - 1)
        + N'. Chay het database/schema/ theo thu tu truoc.';
    THROW 50610, @msg, 1;
END
GO


/* ---------------------------------------------------------------------
   2. Khai báo GUID cố định & mốc thời gian
   --------------------------------------------------------------------- */

DECLARE
    /* Tài khoản (14) */
    @uTruong    UNIQUEIDENTIFIER = '11111111-1111-1111-1111-000000000001',
    @uMai       UNIQUEIDENTIFIER = '11111111-1111-1111-1111-000000000002',
    @uHung      UNIQUEIDENTIFIER = '11111111-1111-1111-1111-000000000003',
    @uLan       UNIQUEIDENTIFIER = '11111111-1111-1111-1111-000000000004',
    @uPhuc      UNIQUEIDENTIFIER = '11111111-1111-1111-1111-000000000005',
    @uHoa       UNIQUEIDENTIFIER = '11111111-1111-1111-1111-000000000006',
    @uMinh      UNIQUEIDENTIFIER = '11111111-1111-1111-1111-000000000007',
    @uThao      UNIQUEIDENTIFIER = '11111111-1111-1111-1111-000000000008',
    @uNam       UNIQUEIDENTIFIER = '11111111-1111-1111-1111-000000000009',
    @uAn        UNIQUEIDENTIFIER = '11111111-1111-1111-1111-000000000010',
    @uKhanh     UNIQUEIDENTIFIER = '11111111-1111-1111-1111-000000000011',
    @uLinh      UNIQUEIDENTIFIER = '11111111-1111-1111-1111-000000000012',
    @uTuan      UNIQUEIDENTIFIER = '11111111-1111-1111-1111-000000000013',
    @uHa        UNIQUEIDENTIFIER = '11111111-1111-1111-1111-000000000014',

    /* Gia đình (2) & Chi nhánh (5) */
    @fam        UNIQUEIDENTIFIER = '22222222-2222-2222-2222-000000000001',
    @famLe      UNIQUEIDENTIFIER = '22222222-2222-2222-2222-000000000002',

    @brTruong   UNIQUEIDENTIFIER = '33333333-3333-3333-3333-000000000001',
    @brThu      UNIQUEIDENTIFIER = '33333333-3333-3333-3333-000000000002',
    @brBa       UNIQUEIDENTIFIER = '33333333-3333-3333-3333-000000000003',
    @brLeND     UNIQUEIDENTIFIER = '33333333-3333-3333-3333-000000000004',
    @brLeHCM    UNIQUEIDENTIFIER = '33333333-3333-3333-3333-000000000005',

    /* Thành viên Họ Nguyễn Văn — 4 thế hệ (17 người) */
    @mOng       UNIQUEIDENTIFIER = '44444444-4444-4444-4444-000000000001', -- Đời 1: Nguyễn Văn Cẩn
    @mBa        UNIQUEIDENTIFIER = '44444444-4444-4444-4444-000000000002', -- Đời 1: Lê Thị Tâm
    @mTruong    UNIQUEIDENTIFIER = '44444444-4444-4444-4444-000000000003', -- Đời 2: Nguyễn Văn Trường
    @mMai       UNIQUEIDENTIFIER = '44444444-4444-4444-4444-000000000004', -- Đời 2 (dâu): Trần Thị Mai
    @mHung      UNIQUEIDENTIFIER = '44444444-4444-4444-4444-000000000005', -- Đời 3: Nguyễn Văn Hùng
    @mLan       UNIQUEIDENTIFIER = '44444444-4444-4444-4444-000000000006', -- Đời 3: Nguyễn Thị Lan
    @mPhuc      UNIQUEIDENTIFIER = '44444444-4444-4444-4444-000000000007', -- Đời 2: Nguyễn Văn Phúc
    @mHoa       UNIQUEIDENTIFIER = '44444444-4444-4444-4444-000000000008', -- Đời 2 (dâu): Phạm Thị Hoa
    @mHanh      UNIQUEIDENTIFIER = '44444444-4444-4444-4444-000000000009', -- Đời 2: Nguyễn Thị Hạnh
    @mDuc       UNIQUEIDENTIFIER = '44444444-4444-4444-4444-000000000010', -- Đời 2 (rể): Hoàng Văn Đức
    @mChau      UNIQUEIDENTIFIER = '44444444-4444-4444-4444-000000000011', -- Đời 3 (dâu): Bùi Minh Châu
    @mMinh      UNIQUEIDENTIFIER = '44444444-4444-4444-4444-000000000012', -- Đời 3: Nguyễn Văn Minh
    @mThao      UNIQUEIDENTIFIER = '44444444-4444-4444-4444-000000000013', -- Đời 3: Nguyễn Thị Thảo
    @mNam       UNIQUEIDENTIFIER = '44444444-4444-4444-4444-000000000014', -- Đời 3 (rể): Đỗ Hoàng Nam
    @mKhanh     UNIQUEIDENTIFIER = '44444444-4444-4444-4444-000000000015', -- Đời 3: Nguyễn Quốc Khánh (chưa gắn UserId)
    @mAn        UNIQUEIDENTIFIER = '44444444-4444-4444-4444-000000000016', -- Đời 4: Nguyễn Gia An
    @mKhoi      UNIQUEIDENTIFIER = '44444444-4444-4444-4444-000000000017', -- Đời 4: Đỗ Minh Khôi

    /* Thành viên Họ Lê Minh — 3 thế hệ (5 người) */
    @mKhai      UNIQUEIDENTIFIER = '44444444-4444-4444-4444-000000000018', -- Đời 1: Lê Minh Khai
    @mBinh      UNIQUEIDENTIFIER = '44444444-4444-4444-4444-000000000019', -- Đời 1: Ngô Thị Bình
    @mTuan      UNIQUEIDENTIFIER = '44444444-4444-4444-4444-000000000020', -- Đời 2: Lê Minh Tuấn
    @mNgoc      UNIQUEIDENTIFIER = '44444444-4444-4444-4444-000000000021', -- Đời 2: Đặng Thị Ngọc
    @mHa        UNIQUEIDENTIFIER = '44444444-4444-4444-4444-000000000022', -- Đời 3: Lê Thu Hà

    /* Thời điểm gốc và chuỗi PasswordHash đánh dấu (backend lifespan tự băm thành 12345678) */
    @t0         DATETIME2(3)     = CASE
                                       WHEN SYSUTCDATETIME() < CAST('2026-11-27T00:00:00' AS DATETIME2(3))
                                           THEN DATEADD(DAY, -330, CAST(SYSUTCDATETIME() AS DATETIME2(3)))
                                       ELSE CAST('2026-01-05T08:00:00' AS DATETIME2(3))
                                   END,
    @seedHash   NVARCHAR(255)    = N'$argon2id$v=19$m=65536,t=3,p=4$Vw0uRIPiTbseiMW0SJQkTw$qEjQQCJMiJrGGnTrXbNGuQQ2560nhaUSdcY8TMZG57E';

BEGIN TRY
    BEGIN TRANSACTION;

    /* -----------------------------------------------------------------
       3. Dọn dữ liệu mẫu cũ theo thứ tự con trước cha
       ----------------------------------------------------------------- */

    IF OBJECT_ID(N'community.Notifications', N'U') IS NOT NULL
        DELETE FROM community.Notifications
        WHERE CAST(Id AS CHAR(36)) LIKE 'F0000008-%'
           OR CAST(FamilyId AS CHAR(36)) LIKE '22222222-%';

    IF OBJECT_ID(N'reports.AiChatMessages', N'U') IS NOT NULL
        DELETE FROM reports.AiChatMessages WHERE CAST(FamilyId AS CHAR(36)) LIKE '22222222-%';

    IF OBJECT_ID(N'heritage.KnowledgeChunks', N'U') IS NOT NULL
        DELETE FROM heritage.KnowledgeChunks WHERE CAST(FamilyId AS CHAR(36)) LIKE '22222222-%';

    DELETE FROM heritage.Honors            WHERE CAST(Id AS CHAR(36)) LIKE 'F0000006-%';
    DELETE FROM heritage.Items             WHERE CAST(Id AS CHAR(36)) LIKE 'EEEEEEEE-%';
    DELETE FROM community.ReportedContents WHERE CAST(Id AS CHAR(36)) LIKE 'F0000007-%';
    DELETE FROM community.EventGalleries   WHERE CAST(Id AS CHAR(36)) LIKE 'F0000005-%';
    DELETE FROM community.EventReminders   WHERE CAST(Id AS CHAR(36)) LIKE 'F0000004-%';
    DELETE FROM community.PostMedia        WHERE CAST(Id AS CHAR(36)) LIKE 'F0000003-%';
    DELETE FROM genealogy.WorkHistories    WHERE CAST(Id AS CHAR(36)) LIKE 'F0000002-%' OR CAST(Id AS CHAR(36)) LIKE '46666666-%';
    DELETE FROM genealogy.Educations       WHERE CAST(Id AS CHAR(36)) LIKE 'F0000001-%' OR CAST(Id AS CHAR(36)) LIKE '45555555-%';
    DELETE FROM core.SystemConfigs         WHERE ConfigKey IN (
        'demo.directory.enabled',
        'demo.family.display_name',
        'site.name',
        'site.theme',
        'auth.allow_registration',
        'ai.rag.top_k_default'
    );
    DELETE FROM reports.AuditLog           WHERE CAST(Id AS CHAR(36)) LIKE 'CCCCCCCC-%';
    DELETE FROM community.EventParticipants WHERE CAST(Id AS CHAR(36)) LIKE 'BBBBBBBB-%';
    DELETE FROM community.Events           WHERE CAST(Id AS CHAR(36)) LIKE 'AAAAAAAA-%';
    DELETE FROM community.Reactions        WHERE CAST(Id AS CHAR(36)) LIKE '99999999-%';
    DELETE FROM community.Comments         WHERE CAST(Id AS CHAR(36)) LIKE '88888888-%';
    DELETE FROM community.Posts            WHERE CAST(Id AS CHAR(36)) LIKE '77777777-%';
    DELETE FROM genealogy.Marriages        WHERE CAST(Id AS CHAR(36)) LIKE '66666666-%';
    DELETE FROM genealogy.ParentChild      WHERE CAST(Id AS CHAR(36)) LIKE '55555555-%';

    IF OBJECT_ID(N'genealogy.MemberClosure', N'U') IS NOT NULL
        DELETE FROM genealogy.MemberClosure
        WHERE CAST(AncestorId AS CHAR(36)) LIKE '44444444-%'
           OR CAST(DescendantId AS CHAR(36)) LIKE '44444444-%';

    DELETE FROM core.MemberVerifications   WHERE CAST(Id AS CHAR(36)) LIKE 'DDDDDDDD-%';
    DELETE FROM genealogy.Members          WHERE CAST(Id AS CHAR(36)) LIKE '44444444-%';
    DELETE FROM core.Branches              WHERE CAST(Id AS CHAR(36)) LIKE '33333333-%';
    DELETE FROM core.Families              WHERE CAST(Id AS CHAR(36)) LIKE '22222222-%';
    DELETE FROM core.Users                 WHERE CAST(UserId AS CHAR(36)) LIKE '11111111-%';

    /* -----------------------------------------------------------------
       4. core.Users (14 tài khoản — phủ đủ admin, family_head, member, guest)
       ----------------------------------------------------------------- */

    INSERT INTO core.Users (UserId, Email, PasswordHash, FullName, Role, IsActive, CreatedAt)
    VALUES
        (@uTruong, N'truong@example.invalid', @seedHash, N'Nguyễn Văn Trường', N'admin',       1, @t0),
        (@uMai,    N'mai@example.invalid',    @seedHash, N'Trần Thị Mai',      N'member',      1, DATEADD(DAY, 1, @t0)),
        (@uHung,   N'hung@example.invalid',   @seedHash, N'Nguyễn Văn Hùng',   N'member',      1, DATEADD(DAY, 2, @t0)),
        (@uLan,    N'lan@example.invalid',    @seedHash, N'Nguyễn Thị Lan',    N'member',      0, DATEADD(DAY, 3, @t0)),
        (@uPhuc,   N'phuc@example.invalid',   @seedHash, N'Nguyễn Văn Phúc',   N'family_head', 1, DATEADD(DAY, 4, @t0)),
        (@uHoa,    N'hoa@example.invalid',    @seedHash, N'Phạm Thị Hoa',      N'member',      1, DATEADD(DAY, 4, @t0)),
        (@uMinh,   N'minh@example.invalid',   @seedHash, N'Nguyễn Văn Minh',   N'member',      1, DATEADD(DAY, 5, @t0)),
        (@uThao,   N'thao@example.invalid',   @seedHash, N'Nguyễn Thị Thảo',   N'member',      1, DATEADD(DAY, 5, @t0)),
        (@uNam,    N'nam@example.invalid',    @seedHash, N'Đỗ Hoàng Nam',      N'member',      1, DATEADD(DAY, 6, @t0)),
        (@uAn,     N'an@example.invalid',     @seedHash, N'Nguyễn Gia An',     N'member',      1, DATEADD(DAY, 6, @t0)),
        (@uKhanh,  N'khanh@example.invalid',  @seedHash, N'Nguyễn Quốc Khánh', N'guest',       1, DATEADD(DAY, 7, @t0)),
        (@uLinh,   N'linh@example.invalid',   @seedHash, N'Vũ Thùy Linh',      N'guest',       1, DATEADD(DAY, 8, @t0)),
        (@uTuan,   N'tuan@example.invalid',   @seedHash, N'Lê Minh Tuấn',      N'family_head', 1, DATEADD(DAY, 9, @t0)),
        (@uHa,     N'ha@example.invalid',     @seedHash, N'Lê Thu Hà',         N'member',      1, DATEADD(DAY, 9, @t0));

    /* -----------------------------------------------------------------
       5. core.Families (2) và core.Branches (5)
       ----------------------------------------------------------------- */

    INSERT INTO core.Families (Id, Name, CreatedAt)
    VALUES
        (@fam,   N'Họ Nguyễn Văn — Thạch Thất', @t0),
        (@famLe, N'Họ Lê Minh — Nam Định',      DATEADD(DAY, 9, @t0));

    INSERT INTO core.Branches (Id, FamilyId, Name, CreatedAt)
    VALUES
        (@brTruong, @fam,   N'Chi trưởng',        @t0),
        (@brThu,    @fam,   N'Chi thứ',           @t0),
        (@brBa,     @fam,   N'Chi ba',            @t0),
        (@brLeND,   @famLe, N'Chi trưởng Nam Định', DATEADD(DAY, 9, @t0)),
        (@brLeHCM,  @famLe, N'Chi thứ TP.HCM',      DATEADD(DAY, 9, @t0));

    /* -----------------------------------------------------------------
       6. genealogy.Members (22 thành viên — 4 thế hệ + 2 gia đình)
       ----------------------------------------------------------------- */

    INSERT INTO genealogy.Members
        (Id, FamilyId, BranchId, UserId, FullName, Gender, BirthDate, Location, CreatedAt)
    VALUES
        /* Họ Nguyễn Văn — Đời 1 */
        (@mOng,    @fam,   @brTruong, NULL,     N'Nguyễn Văn Cẩn',    N'male',   '1938-03-12', N'Thạch Thất, Hà Nội', @t0),
        (@mBa,     @fam,   @brTruong, NULL,     N'Lê Thị Tâm',        N'female', '1942-07-30', N'Thạch Thất, Hà Nội', @t0),

        /* Họ Nguyễn Văn — Đời 2 */
        (@mTruong, @fam,   @brTruong, @uTruong, N'Nguyễn Văn Trường', N'male',   '1968-11-02', N'Hà Nội',             @t0),
        (@mMai,    @fam,   @brTruong, @uMai,    N'Trần Thị Mai',      N'female', '1971-05-18', N'Hà Nội',             @t0),
        (@mPhuc,   @fam,   @brThu,    @uPhuc,   N'Nguyễn Văn Phúc',   N'male',   '1970-08-15', N'Thạch Thất, Hà Nội', DATEADD(DAY, 1, @t0)),
        (@mHoa,    @fam,   @brThu,    @uHoa,    N'Phạm Thị Hoa',      N'female', '1973-12-02', N'Thạch Thất, Hà Nội', DATEADD(DAY, 1, @t0)),
        (@mHanh,   @fam,   @brBa,     NULL,     N'Nguyễn Thị Hạnh',   N'female', '1974-04-22', N'Hải Phòng',          DATEADD(DAY, 1, @t0)),
        (@mDuc,    @fam,   @brBa,     NULL,     N'Hoàng Văn Đức',     N'male',   '1972-09-10', N'Hải Phòng',          DATEADD(DAY, 1, @t0)),

        /* Họ Nguyễn Văn — Đời 3 */
        (@mHung,   @fam,   @brThu,    @uHung,   N'Nguyễn Văn Hùng',   N'male',   '1995-09-24', N'TP. Hồ Chí Minh',    @t0),
        (@mLan,    @fam,   @brThu,    @uLan,    N'Nguyễn Thị Lan',    N'female', '1999-02-14', N'Đà Nẵng',            @t0),
        (@mChau,   @fam,   @brTruong, NULL,     N'Bùi Minh Châu',     N'female', '1996-11-30', N'TP. Hồ Chí Minh',    DATEADD(DAY, 2, @t0)),
        (@mMinh,   @fam,   @brThu,    @uMinh,   N'Nguyễn Văn Minh',   N'male',   '1996-06-19', N'Hà Nội',             DATEADD(DAY, 2, @t0)),
        (@mThao,   @fam,   @brThu,    @uThao,   N'Nguyễn Thị Thảo',   N'female', '1998-12-01', N'Hà Nội',             DATEADD(DAY, 2, @t0)),
        (@mNam,    @fam,   @brThu,    @uNam,    N'Đỗ Hoàng Nam',      N'male',   '1997-03-08', N'Hà Nội',             DATEADD(DAY, 2, @t0)),
        (@mKhanh,  @fam,   @brBa,     NULL,     N'Nguyễn Quốc Khánh', N'male',   '2000-10-15', N'Hải Phòng',          DATEADD(DAY, 2, @t0)),

        /* Họ Nguyễn Văn — Đời 4 */
        (@mAn,     @fam,   @brTruong, @uAn,     N'Nguyễn Gia An',     N'male',   '2023-05-05', N'TP. Hồ Chí Minh',    DATEADD(DAY, 3, @t0)),
        (@mKhoi,   @fam,   @brThu,    NULL,     N'Đỗ Minh Khôi',      N'male',   '2024-08-18', N'Hà Nội',             DATEADD(DAY, 3, @t0)),

        /* Họ Lê Minh — Nam Định (3 đời) */
        (@mKhai,   @famLe, @brLeND,   NULL,     N'Lê Minh Khai',      N'male',   '1945-01-20', N'Nam Định',           DATEADD(DAY, 9, @t0)),
        (@mBinh,   @famLe, @brLeND,   NULL,     N'Ngô Thị Bình',      N'female', '1948-06-11', N'Nam Định',           DATEADD(DAY, 9, @t0)),
        (@mTuan,   @famLe, @brLeND,   @uTuan,   N'Lê Minh Tuấn',      N'male',   '1975-09-03', N'Nam Định',           DATEADD(DAY, 9, @t0)),
        (@mNgoc,   @famLe, @brLeND,   NULL,     N'Đặng Thị Ngọc',     N'female', '1978-11-25', N'Nam Định',           DATEADD(DAY, 9, @t0)),
        (@mHa,     @famLe, @brLeHCM,  @uHa,     N'Lê Thu Hà',         N'female', '2002-04-12', N'TP. Hồ Chí Minh',    DATEADD(DAY, 9, @t0));

    /* -----------------------------------------------------------------
       7. core.SystemConfigs (6 cấu hình)
       ----------------------------------------------------------------- */

    INSERT INTO core.SystemConfigs (ConfigKey, ConfigValue, Description, UpdatedAt)
    VALUES
        ('demo.directory.enabled',  N'true',                         N'Bật danh bạ demo.',                             @t0),
        ('demo.family.display_name',N'Họ Nguyễn Văn — Thạch Thất',   N'Tên gia đình demo mặc định.',                   @t0),
        ('site.name',               N'FamilyConnect',                N'Tên hiển thị của hệ thống gia phả.',            @t0),
        ('site.theme',              N'forest',                       N'Tông màu giao diện mặc định (forest/blue/warm).', @t0),
        ('auth.allow_registration', N'true',                         N'Cho phép đăng ký tài khoản mới.',               @t0),
        ('ai.rag.top_k_default',    N'3',                            N'Số đoạn tư liệu mặc định khi tìm kiếm ngữ nghĩa AI.', @t0);

    /* -----------------------------------------------------------------
       8. genealogy.Educations (14 bản ghi) & WorkHistories (18 bản ghi)
       ----------------------------------------------------------------- */

    INSERT INTO genealogy.Educations
        (Id, MemberId, Institution, Degree, StartDate, EndDate, CreatedAt)
    VALUES
        ('45555555-5555-5555-5555-000000000001', @mTruong, N'Đại học Sư phạm Hà Nội',        N'Cử nhân Sư phạm Toán',       '1986-09-01', '1990-06-30', @t0),
        ('45555555-5555-5555-5555-000000000002', @mHung,   N'Đại học Bách Khoa TP.HCM',      N'Kỹ sư Công nghệ thông tin',  '2013-09-01', '2018-06-30', @t0),
        ('45555555-5555-5555-5555-000000000003', @mLan,    N'Đại học Kinh tế Đà Nẵng',       N'Cử nhân Quản trị kinh doanh','2017-09-01', '2021-06-30', @t0),
        ('45555555-5555-5555-5555-000000000004', @mMai,    N'Học viện Tài chính',            N'Cử nhân Kế toán',            '1989-09-01', '1993-06-30', @t0),
        ('45555555-5555-5555-5555-000000000005', @mPhuc,   N'Đại học Kiến trúc Hà Nội',      N'Kiến trúc sư Nội thất',      '1988-09-01', '1993-06-30', @t0),
        ('45555555-5555-5555-5555-000000000006', @mHoa,    N'Đại học Thương mại Hà Nội',     N'Cử nhân Thương mại',         '1991-09-01', '1995-06-30', @t0),
        ('45555555-5555-5555-5555-000000000007', @mHanh,   N'Đại học Hàng hải Việt Nam',     N'Cử nhân Kinh tế biển',       '1992-09-01', '1996-06-30', @t0),
        ('45555555-5555-5555-5555-000000000008', @mChau,   N'Đại học Kinh tế TP.HCM',        N'Thạc sĩ Tài chính',          '2014-09-01', '2020-06-30', @t0),
        ('45555555-5555-5555-5555-000000000009', @mMinh,   N'Đại học Xây dựng Hà Nội',       N'Kỹ sư Xây dựng dân dụng',    '2014-09-01', '2019-06-30', @t0),
        ('45555555-5555-5555-5555-000000000010', @mThao,   N'Đại học Y Hà Nội',              N'Bác sĩ Đa khoa',             '2016-09-01', '2022-06-30', @t0),
        ('45555555-5555-5555-5555-000000000011', @mNam,    N'Đại học Bách Khoa Hà Nội',      N'Kỹ sư Khoa học máy tính',    '2015-09-01', '2020-06-30', @t0),
        ('45555555-5555-5555-5555-000000000012', @mKhanh,  N'Đại học Giao thông Vận tải',    N'Kỹ sư Logistics',            '2018-09-01', '2023-06-30', @t0),
        ('45555555-5555-5555-5555-000000000013', @mTuan,   N'Đại học Nông nghiệp Hà Nội',    N'Kỹ sư Nông học',             '1993-09-01', '1997-06-30', @t0),
        ('45555555-5555-5555-5555-000000000014', @mHa,     N'Đại học Ngoại thương CS2',      N'Cử nhân Kinh tế đối ngoại',  '2020-09-01', '2024-06-30', @t0);

    INSERT INTO genealogy.WorkHistories
        (Id, MemberId, Company, Position, StartDate, EndDate, CreatedAt)
    VALUES
        ('46666666-6666-6666-6666-000000000001', @mOng,    N'Xưởng mộc truyền thống Thạch Thất', N'Thợ mộc cả / Nghệ nhân',     '1960-01-01', '2005-12-31', @t0),
        ('F0000002-0000-0000-0000-000000000001', @mTruong, N'Trường THCS Thạch Thất',            N'Giáo viên Toán',             '1990-08-01', '1991-08-31', @t0),
        ('46666666-6666-6666-6666-000000000002', @mTruong, N'Trường THPT Thạch Thất',            N'Giáo viên Toán / Tổ trưởng', '1991-09-01', NULL,         @t0),
        ('46666666-6666-6666-6666-000000000003', @mMai,    N'Công ty Thương mại Hà Tây',         N'Kế toán tổng hợp',           '1995-03-01', NULL,         @t0),
        ('46666666-6666-6666-6666-000000000004', @mHung,   N'Công ty Phần mềm FPT',              N'Kỹ sư phần mềm',             '2018-08-01', '2022-12-31', @t0),
        ('46666666-6666-6666-6666-000000000005', @mHung,   N'Tập đoàn Công nghệ VNG',            N'Kỹ sư hệ thống dữ liệu',     '2023-01-15', NULL,         @t0),
        ('46666666-6666-6666-6666-000000000006', @mLan,    N'Ngân hàng TMCP Á Châu Đà Nẵng',     N'Chuyên viên khách hàng',     '2021-09-01', NULL,         @t0),
        ('46666666-6666-6666-6666-000000000007', @mPhuc,   N'Xưởng mộc mỹ nghệ Phúc An',         N'Giám đốc / Nghệ nhân mộc',   '1995-05-01', NULL,         @t0),
        ('46666666-6666-6666-6666-000000000008', @mHoa,    N'Xưởng mộc mỹ nghệ Phúc An',         N'Quản lý tài chính',          '1996-01-01', NULL,         @t0),
        ('46666666-6666-6666-6666-000000000009', @mHanh,   N'Cảng Hải Phòng',                    N'Trưởng phòng điều độ',       '1998-04-01', NULL,         @t0),
        ('46666666-6666-6666-6666-000000000010', @mDuc,    N'Công ty Vận tải Biển Đông',         N'Kỹ sư máy tàu',              '1996-07-01', NULL,         @t0),
        ('46666666-6666-6666-6666-000000000011', @mChau,   N'Công ty Kiểm toán Deloitte VN',     N'Chuyên viên kiểm toán',      '2018-09-01', NULL,         @t0),
        ('46666666-6666-6666-6666-000000000012', @mMinh,   N'Tổng công ty Xây dựng Vinaconex',   N'Kỹ sư kết cấu công trình',   '2019-08-01', NULL,         @t0),
        ('46666666-6666-6666-6666-000000000013', @mThao,   N'Bệnh viện Nhi Trung ương',          N'Bác sĩ nội trú Nhi khoa',    '2022-09-01', NULL,         @t0),
        ('46666666-6666-6666-6666-000000000014', @mNam,    N'Viettel AI Center',                 N'Kỹ sư Trí tuệ nhân tạo',     '2020-08-01', NULL,         @t0),
        ('46666666-6666-6666-6666-000000000015', @mKhanh,  N'Công ty Logistics Gemadept',        N'Chuyên viên xuất nhập khẩu', '2023-08-01', NULL,         @t0),
        ('46666666-6666-6666-6666-000000000016', @mTuan,   N'Hợp tác xã Nông sản Nam Định',      N'Chủ nhiệm HTX',              '2005-01-01', NULL,         @t0),
        ('46666666-6666-6666-6666-000000000017', @mHa,     N'Công ty Xuất nhập khẩu Minh Phú',   N'Chuyên viên kinh doanh',     '2024-08-01', NULL,         @t0);

    /* -----------------------------------------------------------------
       9. core.MemberVerifications (4 yêu cầu: 2 approved, 2 pending)
       Lưu ý: DDDDDDDD-...-0003 là @uKhanh (active, guest) xin liên kết
       @mKhanh (chưa gắn UserId) -> sẵn sàng bấm Duyệt ngay ở /member-approval!
       ----------------------------------------------------------------- */

    INSERT INTO core.MemberVerifications (Id, UserId, MemberId, Status, CreatedAt)
    VALUES
        ('DDDDDDDD-DDDD-DDDD-DDDD-000000000001', @uHung,  @mHung,  N'approved', DATEADD(DAY, 4, @t0)),
        ('DDDDDDDD-DDDD-DDDD-DDDD-000000000002', @uLan,   @mLan,   N'pending',  DATEADD(DAY, 5, @t0)),
        ('DDDDDDDD-DDDD-DDDD-DDDD-000000000003', @uKhanh, @mKhanh, N'pending',  DATEADD(DAY, 8, @t0)),
        ('DDDDDDDD-DDDD-DDDD-DDDD-000000000004', @uMinh,  @mMinh,  N'approved', DATEADD(DAY, 6, @t0));

    /* -----------------------------------------------------------------
       10. genealogy.ParentChild (24 cạnh) & MemberClosure (tự tính đầy đủ)
       Mỗi người con có đúng 2 cha mẹ, hoàn toàn không có chu trình.
       ----------------------------------------------------------------- */

    INSERT INTO genealogy.ParentChild (Id, ParentId, ChildId, CreatedAt)
    VALUES
        /* Đời 1 -> Đời 2 (Họ Nguyễn Văn: Trường, Phúc, Hạnh) */
        ('55555555-5555-5555-5555-000000000001', @mOng,    @mTruong, @t0),
        ('55555555-5555-5555-5555-000000000002', @mBa,     @mTruong, @t0),
        ('55555555-5555-5555-5555-000000000007', @mOng,    @mPhuc,   @t0),
        ('55555555-5555-5555-5555-000000000008', @mBa,     @mPhuc,   @t0),
        ('55555555-5555-5555-5555-000000000009', @mOng,    @mHanh,   @t0),
        ('55555555-5555-5555-5555-000000000010', @mBa,     @mHanh,   @t0),

        /* Đời 2 -> Đời 3 (Con ông Trường & bà Mai: Hùng, Lan) */
        ('55555555-5555-5555-5555-000000000003', @mTruong, @mHung,   @t0),
        ('55555555-5555-5555-5555-000000000004', @mMai,    @mHung,   @t0),
        ('55555555-5555-5555-5555-000000000005', @mTruong, @mLan,    @t0),
        ('55555555-5555-5555-5555-000000000006', @mMai,    @mLan,    @t0),

        /* Đời 2 -> Đời 3 (Con ông Phúc & bà Hoa: Minh, Thảo) */
        ('55555555-5555-5555-5555-000000000011', @mPhuc,   @mMinh,   @t0),
        ('55555555-5555-5555-5555-000000000012', @mHoa,    @mMinh,   @t0),
        ('55555555-5555-5555-5555-000000000013', @mPhuc,   @mThao,   @t0),
        ('55555555-5555-5555-5555-000000000014', @mHoa,    @mThao,   @t0),

        /* Đời 2 -> Đời 3 (Con bà Hạnh & ông Đức: Khánh) */
        ('55555555-5555-5555-5555-000000000015', @mHanh,   @mKhanh,  @t0),
        ('55555555-5555-5555-5555-000000000016', @mDuc,    @mKhanh,  @t0),

        /* Đời 3 -> Đời 4 (Con anh Hùng & chị Châu: An; Con chị Thảo & anh Nam: Khôi) */
        ('55555555-5555-5555-5555-000000000017', @mHung,   @mAn,     @t0),
        ('55555555-5555-5555-5555-000000000018', @mChau,   @mAn,     @t0),
        ('55555555-5555-5555-5555-000000000019', @mThao,   @mKhoi,   @t0),
        ('55555555-5555-5555-5555-000000000020', @mNam,    @mKhoi,   @t0),

        /* Họ Lê Minh: Khai + Bình -> Tuấn; Tuấn + Ngọc -> Hà */
        ('55555555-5555-5555-5555-000000000021', @mKhai,   @mTuan,   DATEADD(DAY, 9, @t0)),
        ('55555555-5555-5555-5555-000000000022', @mBinh,   @mTuan,   DATEADD(DAY, 9, @t0)),
        ('55555555-5555-5555-5555-000000000023', @mTuan,   @mHa,     DATEADD(DAY, 9, @t0)),
        ('55555555-5555-5555-5555-000000000024', @mNgoc,   @mHa,     DATEADD(DAY, 9, @t0));

    IF OBJECT_ID(N'genealogy.MemberClosure', N'U') IS NOT NULL
    BEGIN
        ;WITH SeedTree AS
        (
            SELECT m.[Id] AS AncestorId, m.[Id] AS DescendantId, 0 AS Depth
            FROM [genealogy].[Members] m
            WHERE CAST(m.[Id] AS CHAR(36)) LIKE '44444444-%'
            UNION ALL
            SELECT t.AncestorId, pc.[ChildId], t.Depth + 1
            FROM SeedTree t
            INNER JOIN [genealogy].[ParentChild] pc ON pc.[ParentId] = t.DescendantId
        )
        INSERT INTO [genealogy].[MemberClosure] ([AncestorId], [DescendantId], [Depth])
        SELECT AncestorId, DescendantId, MIN(Depth)
        FROM SeedTree
        GROUP BY AncestorId, DescendantId;
    END;

    /* -----------------------------------------------------------------
       11. genealogy.Marriages (8 cặp vợ chồng)
       Sắp xếp theo CONVERT(CHAR(36), ...) để luôn thỏa CK_Marriages_SpousesOrdered.
       ----------------------------------------------------------------- */

    INSERT INTO genealogy.Marriages (Id, Spouse1Id, Spouse2Id, MarriedDate, CreatedAt)
    VALUES
        ('66666666-6666-6666-6666-000000000001',
         CASE WHEN CONVERT(CHAR(36), @mOng)    < CONVERT(CHAR(36), @mBa)   THEN @mOng    ELSE @mBa   END,
         CASE WHEN CONVERT(CHAR(36), @mOng)    < CONVERT(CHAR(36), @mBa)   THEN @mBa     ELSE @mOng  END,
         '1965-12-20', @t0),
        ('66666666-6666-6666-6666-000000000002',
         CASE WHEN CONVERT(CHAR(36), @mTruong) < CONVERT(CHAR(36), @mMai)  THEN @mTruong ELSE @mMai  END,
         CASE WHEN CONVERT(CHAR(36), @mTruong) < CONVERT(CHAR(36), @mMai)  THEN @mMai    ELSE @mTruong END,
         '1994-04-10', @t0),
        ('66666666-6666-6666-6666-000000000003',
         CASE WHEN CONVERT(CHAR(36), @mPhuc)   < CONVERT(CHAR(36), @mHoa)  THEN @mPhuc   ELSE @mHoa  END,
         CASE WHEN CONVERT(CHAR(36), @mPhuc)   < CONVERT(CHAR(36), @mHoa)  THEN @mHoa    ELSE @mPhuc END,
         '1995-02-18', @t0),
        ('66666666-6666-6666-6666-000000000004',
         CASE WHEN CONVERT(CHAR(36), @mHanh)   < CONVERT(CHAR(36), @mDuc)  THEN @mHanh   ELSE @mDuc  END,
         CASE WHEN CONVERT(CHAR(36), @mHanh)   < CONVERT(CHAR(36), @mDuc)  THEN @mDuc    ELSE @mHanh END,
         '1999-11-12', @t0),
        ('66666666-6666-6666-6666-000000000005',
         CASE WHEN CONVERT(CHAR(36), @mHung)   < CONVERT(CHAR(36), @mChau) THEN @mHung   ELSE @mChau END,
         CASE WHEN CONVERT(CHAR(36), @mHung)   < CONVERT(CHAR(36), @mChau) THEN @mChau   ELSE @mHung END,
         '2021-10-10', @t0),
        ('66666666-6666-6666-6666-000000000006',
         CASE WHEN CONVERT(CHAR(36), @mThao)   < CONVERT(CHAR(36), @mNam)  THEN @mThao   ELSE @mNam  END,
         CASE WHEN CONVERT(CHAR(36), @mThao)   < CONVERT(CHAR(36), @mNam)  THEN @mNam    ELSE @mThao END,
         '2023-03-15', @t0),
        ('66666666-6666-6666-6666-000000000007',
         CASE WHEN CONVERT(CHAR(36), @mKhai)   < CONVERT(CHAR(36), @mBinh) THEN @mKhai   ELSE @mBinh END,
         CASE WHEN CONVERT(CHAR(36), @mKhai)   < CONVERT(CHAR(36), @mBinh) THEN @mBinh   ELSE @mKhai END,
         '1972-02-08', DATEADD(DAY, 9, @t0)),
        ('66666666-6666-6666-6666-000000000008',
         CASE WHEN CONVERT(CHAR(36), @mTuan)   < CONVERT(CHAR(36), @mNgoc) THEN @mTuan   ELSE @mNgoc END,
         CASE WHEN CONVERT(CHAR(36), @mTuan)   < CONVERT(CHAR(36), @mNgoc) THEN @mNgoc   ELSE @mTuan END,
         '2000-12-05', DATEADD(DAY, 9, @t0));

    /* -----------------------------------------------------------------
       12. community.Posts (15 bài viết — đủ phân trang 2 trang),
           PostMedia (12 ảnh HTTPS thật), Comments (24), Reactions (32),
           ReportedContents (3)
       ----------------------------------------------------------------- */

    INSERT INTO community.Posts (Id, UserId, FamilyId, Content, IsAnnouncement, CreatedAt)
    VALUES
        ('77777777-7777-7777-7777-000000000001', @uTruong, @fam,
         N'Nhà mình đã scan xong cuốn gia phả cũ viết tay từ năm 1998, mọi người vào mục Di sản xem và góp ý thêm thông tin các chi nhánh nhé.', 1, DATEADD(DAY, 10, @t0)),
        ('77777777-7777-7777-7777-000000000002', @uHung,   @fam,
         N'Ảnh chụp buổi giỗ tổ năm ngoái con đã tải lên thư viện ảnh của sự kiện. Cả ba chi trưởng, thứ, ba năm ngoái đều về đông đủ.', 0, DATEADD(DAY, 12, @t0)),
        ('77777777-7777-7777-7777-000000000003', @uPhuc,   @fam,
         N'THÔNG BÁO KẾ HOẠCH TU SỬA SÂN NHÀ THỜ HỌ: Ban đại diện dòng họ dự kiến lát lại gạch bát tràng sân trước và sơn thếp lại hoành phi câu đối trước dịp lễ cuối năm. Kính mời đại diện các chi cho ý kiến.', 1, DATEADD(DAY, 25, @t0)),
        ('77777777-7777-7777-7777-000000000004', @uMai,    @fam,
         N'Chiều nay cả nhà nấu chè kho và gói bánh chưng chuẩn bị lễ giỗ. Các cháu ở xa nhớ gửi ảnh chúc sức khỏe ông bà nhé!', 0, DATEADD(DAY, 32, @t0)),
        ('77777777-7777-7777-7777-000000000005', @uMinh,   @fam,
         N'Em vừa khảo sát lại kết cấu mái gỗ lim nhà thờ họ Thạch Thất. Phần vì kèo do cụ Cẩn dựng năm 1975-1977 vẫn còn rất chắc chắn, chỉ cần thay một số ngói mũi hài bị rạn.', 0, DATEADD(DAY, 45, @t0)),
        ('77777777-7777-7777-7777-000000000006', @uThao,   @fam,
         N'Chia sẻ nhỏ cho các bác và cô chú: Thời tiết chuyển mùa lạnh, người lớn tuổi trong họ nhớ giữ ấm buổi sáng và đo huyết áp đều đặn. Nếu cần tư vấn đơn thuốc cứ nhắn cho cháu Thảo nhé.', 0, DATEADD(DAY, 60, @t0)),
        ('77777777-7777-7777-7777-000000000007', @uTruong, @fam,
         N'THÔNG BÁO QUỸ KHUYẾN HỌC DÒNG HỌ NĂM 2026: Năm nay quỹ khuyến học họ Nguyễn Văn dành 15 suất học bổng cho các cháu đạt danh hiệu học sinh giỏi và đỗ đại học. Hạn nộp danh sách đến hết tháng 12/2026.', 1, DATEADD(DAY, 90, @t0)),
        ('77777777-7777-7777-7777-000000000008', @uPhuc,   @fam,
         N'Xưởng mộc Phúc An vừa hoàn thiện bộ bàn thờ gỗ gụ chạm tứ linh theo mẫu cổ của cụ Cẩn truyền lại. Mời các anh chị em cuối tuần rảnh ghé xưởng thưởng trà xem tác phẩm.', 0, DATEADD(DAY, 115, @t0)),
        ('77777777-7777-7777-7777-000000000009', @uHung,   @fam,
         N'Bé Gia An hôm nay tròn 3 tuổi, rất thích xem ảnh ông cố Cẩn và nghe kể chuyện làng nghề mộc Thạch Thất. Con đăng vài tấm kỷ niệm của hai bố con ở TP.HCM.', 0, DATEADD(DAY, 140, @t0)),
        ('77777777-7777-7777-7777-000000000010', @uNam,    @fam,
         N'Cuối tuần vừa rồi vợ chồng con đưa bé Khôi về thăm nhà thờ họ và gặp gỡ bác Trường, chú Phúc. Không khí làng quê thanh bình quá!', 0, DATEADD(DAY, 180, @t0)),
        ('77777777-7777-7777-7777-000000000011', @uHoa,    @fam,
         N'Danh sách đóng góp quỹ tu sửa nhà thờ họ đợt 1 đã được tổng hợp đầy đủ, công khai minh bạch. Cô cảm ơn tấm lòng của toàn thể con cháu các chi.', 0, DATEADD(DAY, 220, @t0)),
        ('77777777-7777-7777-7777-000000000012', @uMinh,   @fam,
         N'Chia sẻ bản vẽ 3D phối cảnh khu vườn và cổng tam quan mới cho nhà thờ họ Nguyễn Văn — Thạch Thất. Mọi người xem bố cục cây xanh thế này đã hài hòa chưa ạ?', 0, DATEADD(DAY, 280, @t0)),
        ('77777777-7777-7777-7777-000000000013', @uTruong, @fam,
         N'Nhắc lịch họp mặt cuối năm và lễ tổng kết quỹ khuyến học vào tháng 12/2026. Mọi người vào mục Lịch gia đình xác nhận tham dự (RSVP) để ban tổ chức chuẩn bị cỗ nhé.', 1, DATEADD(DAY, 320, @t0)),
        /* Bài viết cho Gia đình 2: Họ Lê Minh — Nam Định */
        ('77777777-7777-7777-7777-000000000014', @uTuan,   @famLe,
         N'Chào mừng con cháu họ Lê Minh — Nam Định cùng tham gia không gian FamilyConnect để kết nối hai chi Bắc - Nam.', 1, DATEADD(DAY, 30, @t0)),
        ('77777777-7777-7777-7777-000000000015', @uHa,     @famLe,
         N'Con vừa đặt vé máy bay từ TP.HCM về Nam Định ăn Tết sớm với ông bà nội và bố mẹ. Hẹn gặp cả nhà mình nhé!', 0, DATEADD(DAY, 310, @t0));

    /* PostMedia: Dùng đường dẫn file tĩnh cục bộ trong apps/web/public/media/posts/ (hoạt động 100% cả Offline & Online) */
    INSERT INTO community.PostMedia (Id, PostId, MediaUrl, MediaType, CreatedAt)
    VALUES
        ('F0000003-0000-0000-0000-000000000001', '77777777-7777-7777-7777-000000000001', N'/media/posts/fc-giapha-scan.jpg',          N'image', DATEADD(DAY, 10, @t0)),
        ('F0000003-0000-0000-0000-000000000002', '77777777-7777-7777-7777-000000000002', N'/media/posts/fc-gioto-2025.jpg',           N'image', DATEADD(DAY, 12, @t0)),
        ('F0000003-0000-0000-0000-000000000003', '77777777-7777-7777-7777-000000000002', N'/media/posts/fc-gioto-san-nha-tho.jpg',    N'image', DATEADD(DAY, 12, @t0)),
        ('F0000003-0000-0000-0000-000000000004', '77777777-7777-7777-7777-000000000003', N'/media/posts/fc-nha-tho-tu-sua.jpg',       N'image', DATEADD(DAY, 25, @t0)),
        ('F0000003-0000-0000-0000-000000000005', '77777777-7777-7777-7777-000000000004', N'/media/posts/fc-banh-chung-tet.jpg',       N'image', DATEADD(DAY, 32, @t0)),
        ('F0000003-0000-0000-0000-000000000006', '77777777-7777-7777-7777-000000000005', N'/media/posts/fc-mai-go-lim.jpg',           N'image', DATEADD(DAY, 45, @t0)),
        ('F0000003-0000-0000-0000-000000000007', '77777777-7777-7777-7777-000000000008', N'/media/posts/fc-xuong-moc-thach-that.jpg', N'image', DATEADD(DAY, 115, @t0)),
        ('F0000003-0000-0000-0000-000000000008', '77777777-7777-7777-7777-000000000008', N'/media/posts/fc-cham-khac-go.jpg',         N'image', DATEADD(DAY, 115, @t0)),
        ('F0000003-0000-0000-0000-000000000009', '77777777-7777-7777-7777-000000000009', N'/media/posts/fc-gia-an-hcm.jpg',           N'image', DATEADD(DAY, 140, @t0)),
        ('F0000003-0000-0000-0000-000000000010', '77777777-7777-7777-7777-000000000010', N'/media/posts/fc-ve-que-thach-that.jpg',    N'image', DATEADD(DAY, 180, @t0)),
        ('F0000003-0000-0000-0000-000000000011', '77777777-7777-7777-7777-000000000012', N'/media/posts/fc-cong-tam-quan-3d.jpg',     N'image', DATEADD(DAY, 280, @t0)),
        ('F0000003-0000-0000-0000-000000000012', '77777777-7777-7777-7777-000000000014', N'/media/posts/fc-ho-le-nam-dinh.jpg',       N'image', DATEADD(DAY, 30, @t0));

    INSERT INTO community.Comments (Id, PostId, UserId, Content, CreatedAt)
    VALUES
        ('88888888-8888-8888-8888-000000000001', '77777777-7777-7777-7777-000000000001', @uMai,    N'Cảm ơn anh, chữ trong bản scan đọc rõ lắm.', DATEADD(DAY, 10, @t0)),
        ('88888888-8888-8888-8888-000000000002', '77777777-7777-7777-7777-000000000001', @uHung,   N'Con sẽ gõ lại phần chữ Nôm sang chữ quốc ngữ để Trợ lý AI học luôn ạ.', DATEADD(DAY, 11, @t0)),
        ('88888888-8888-8888-8888-000000000003', '77777777-7777-7777-7777-000000000002', @uTruong, N'Ảnh đẹp lắm, nhớ ghi chú tên từng bác trong ảnh để con cháu đời sau biết.', DATEADD(DAY, 12, @t0)),
        ('88888888-8888-8888-8888-000000000004', '77777777-7777-7777-7777-000000000002', @uPhuc,   N'Năm tới chi thứ sẽ bố trí thêm phông bạt cho rộng rãi.', DATEADD(DAY, 13, @t0)),
        ('88888888-8888-8888-8888-000000000005', '77777777-7777-7777-7777-000000000003', @uTruong, N'Nhất trí cao với phương án lát gạch bát tràng, giữ đúng nét cổ kính.', DATEADD(DAY, 26, @t0)),
        ('88888888-8888-8888-8888-000000000006', '77777777-7777-7777-7777-000000000003', @uMinh,   N'Cháu xin nhận phần lên dự toán vật tư và giám sát thi công miễn phí ạ.', DATEADD(DAY, 26, @t0)),
        ('88888888-8888-8888-8888-000000000007', '77777777-7777-7777-7777-000000000003', @uHung,   N'Vợ chồng con ở TP.HCM xin gửi ủng hộ quỹ tu sửa qua tài khoản cô Hoa nhé.', DATEADD(DAY, 27, @t0)),
        ('88888888-8888-8888-8888-000000000008', '77777777-7777-7777-7777-000000000004', @uThao,   N'Nhìn nồi bánh chưng nhớ quê quá bác Mai ơi!', DATEADD(DAY, 32, @t0)),
        ('88888888-8888-8888-8888-000000000009', '77777777-7777-7777-7777-000000000004', @uHoa,    N'Sáng mai em sang phụ chị gói bánh nhé.', DATEADD(DAY, 32, @t0)),
        ('88888888-8888-8888-8888-000000000010', '77777777-7777-7777-7777-000000000005', @uPhuc,   N'Gỗ lim xưa cụ Cẩn chọn kỹ lắm, gần 50 năm mà chưa hề mối mọt.', DATEADD(DAY, 46, @t0)),
        ('88888888-8888-8888-8888-000000000011', '77777777-7777-7777-7777-000000000006', @uTruong, N'Cảm ơn bác sĩ Thảo, cả nhà có bác sĩ trẻ thật yên tâm.', DATEADD(DAY, 61, @t0)),
        ('88888888-8888-8888-8888-000000000012', '77777777-7777-7777-7777-000000000006', @uMai,    N'Cảm ơn cháu nhiều, bác sẽ nhắc ông uống thuốc đúng giờ.', DATEADD(DAY, 61, @t0)),
        ('88888888-8888-8888-8888-000000000013', '77777777-7777-7777-7777-000000000007', @uPhuc,   N'Chi thứ năm nay có 4 cháu đạt học sinh giỏi, chú sẽ gửi danh sách sớm.', DATEADD(DAY, 91, @t0)),
        ('88888888-8888-8888-8888-000000000014', '77777777-7777-7777-7777-000000000007', @uNam,    N'Ý nghĩa quá ạ, vợ chồng con xin góp thêm vào quỹ khuyến học năm nay.', DATEADD(DAY, 92, @t0)),
        ('88888888-8888-8888-8888-000000000015', '77777777-7777-7777-7777-000000000008', @uTruong, N'Đường nét chạm khắc tinh xảo đúng chất Thạch Thất!', DATEADD(DAY, 116, @t0)),
        ('88888888-8888-8888-8888-000000000016', '77777777-7777-7777-7777-000000000008', @uMinh,   N'Bố làm bộ này mất hơn hai tháng, kỳ công lắm ạ.', DATEADD(DAY, 116, @t0)),
        ('88888888-8888-8888-8888-000000000017', '77777777-7777-7777-7777-000000000009', @uMai,    N'Chúc cháu nội Gia An hay ăn chóng lớn, Tết nhớ về với ông bà nhé!', DATEADD(DAY, 141, @t0)),
        ('88888888-8888-8888-8888-000000000018', '77777777-7777-7777-7777-000000000009', @uThao,   N'Em An càng lớn càng giống anh Hùng quá!', DATEADD(DAY, 141, @t0)),
        ('88888888-8888-8888-8888-000000000019', '77777777-7777-7777-7777-000000000010', @uHoa,    N'Lần sau hai đứa về ở chơi lâu hơn nha.', DATEADD(DAY, 181, @t0)),
        ('88888888-8888-8888-8888-000000000020', '77777777-7777-7777-7777-000000000011', @uHung,   N'Cảm ơn cô Hoa đã ghi chép rất rõ ràng và chu đáo ạ.', DATEADD(DAY, 221, @t0)),
        ('88888888-8888-8888-8888-000000000021', '77777777-7777-7777-7777-000000000012', @uTruong, N'Phối cảnh rất đẹp, nên trồng thêm cây đại hoặc cây hoa sữa góc sân.', DATEADD(DAY, 281, @t0)),
        ('88888888-8888-8888-8888-000000000022', '77777777-7777-7777-7777-000000000013', @uPhuc,   N'Nhà chú đã bấm xác nhận tham dự đầy đủ trên Lịch gia đình rồi nhé.', DATEADD(DAY, 321, @t0)),
        ('88888888-8888-8888-8888-000000000023', '77777777-7777-7777-7777-000000000013', @uMinh,   N'Em Minh xác nhận tham dự ạ!', DATEADD(DAY, 321, @t0)),
        ('88888888-8888-8888-8888-000000000024', '77777777-7777-7777-7777-000000000014', @uHa,     N'Tuyệt vời quá bố ơi, con đã cập nhật đầy đủ hồ sơ của con rồi ạ.', DATEADD(DAY, 31, @t0));

    INSERT INTO community.Reactions (Id, PostId, UserId, Type, CreatedAt)
    VALUES
        ('99999999-9999-9999-9999-000000000001', '77777777-7777-7777-7777-000000000001', @uMai,    N'Like', DATEADD(DAY, 10, @t0)),
        ('99999999-9999-9999-9999-000000000002', '77777777-7777-7777-7777-000000000001', @uHung,   N'Love', DATEADD(DAY, 11, @t0)),
        ('99999999-9999-9999-9999-000000000003', '77777777-7777-7777-7777-000000000002', @uTruong, N'Like', DATEADD(DAY, 12, @t0)),
        ('99999999-9999-9999-9999-000000000004', '77777777-7777-7777-7777-000000000001', @uPhuc,   N'Love', DATEADD(DAY, 11, @t0)),
        ('99999999-9999-9999-9999-000000000005', '77777777-7777-7777-7777-000000000001', @uMinh,   N'Wow',  DATEADD(DAY, 11, @t0)),
        ('99999999-9999-9999-9999-000000000006', '77777777-7777-7777-7777-000000000001', @uThao,   N'Like', DATEADD(DAY, 12, @t0)),
        ('99999999-9999-9999-9999-000000000007', '77777777-7777-7777-7777-000000000002', @uMai,    N'Love', DATEADD(DAY, 12, @t0)),
        ('99999999-9999-9999-9999-000000000008', '77777777-7777-7777-7777-000000000002', @uPhuc,   N'Like', DATEADD(DAY, 13, @t0)),
        ('99999999-9999-9999-9999-000000000009', '77777777-7777-7777-7777-000000000002', @uHoa,    N'Love', DATEADD(DAY, 13, @t0)),
        ('99999999-9999-9999-9999-000000000010', '77777777-7777-7777-7777-000000000003', @uTruong, N'Like', DATEADD(DAY, 25, @t0)),
        ('99999999-9999-9999-9999-000000000011', '77777777-7777-7777-7777-000000000003', @uMinh,   N'Like', DATEADD(DAY, 26, @t0)),
        ('99999999-9999-9999-9999-000000000012', '77777777-7777-7777-7777-000000000003', @uHung,   N'Love', DATEADD(DAY, 27, @t0)),
        ('99999999-9999-9999-9999-000000000013', '77777777-7777-7777-7777-000000000004', @uThao,   N'Love', DATEADD(DAY, 32, @t0)),
        ('99999999-9999-9999-9999-000000000014', '77777777-7777-7777-7777-000000000004', @uHoa,    N'Haha', DATEADD(DAY, 32, @t0)),
        ('99999999-9999-9999-9999-000000000015', '77777777-7777-7777-7777-000000000005', @uTruong, N'Wow',  DATEADD(DAY, 45, @t0)),
        ('99999999-9999-9999-9999-000000000016', '77777777-7777-7777-7777-000000000005', @uPhuc,   N'Like', DATEADD(DAY, 46, @t0)),
        ('99999999-9999-9999-9999-000000000017', '77777777-7777-7777-7777-000000000006', @uTruong, N'Love', DATEADD(DAY, 60, @t0)),
        ('99999999-9999-9999-9999-000000000018', '77777777-7777-7777-7777-000000000006', @uMai,    N'Love', DATEADD(DAY, 61, @t0)),
        ('99999999-9999-9999-9999-000000000019', '77777777-7777-7777-7777-000000000007', @uPhuc,   N'Love', DATEADD(DAY, 90, @t0)),
        ('99999999-9999-9999-9999-000000000020', '77777777-7777-7777-7777-000000000007', @uNam,    N'Like', DATEADD(DAY, 91, @t0)),
        ('99999999-9999-9999-9999-000000000021', '77777777-7777-7777-7777-000000000007', @uHung,   N'Love', DATEADD(DAY, 92, @t0)),
        ('99999999-9999-9999-9999-000000000022', '77777777-7777-7777-7777-000000000008', @uTruong, N'Wow',  DATEADD(DAY, 115, @t0)),
        ('99999999-9999-9999-9999-000000000023', '77777777-7777-7777-7777-000000000008', @uMinh,   N'Love', DATEADD(DAY, 116, @t0)),
        ('99999999-9999-9999-9999-000000000024', '77777777-7777-7777-7777-000000000009', @uMai,    N'Love', DATEADD(DAY, 140, @t0)),
        ('99999999-9999-9999-9999-000000000025', '77777777-7777-7777-7777-000000000009', @uThao,   N'Love', DATEADD(DAY, 141, @t0)),
        ('99999999-9999-9999-9999-000000000026', '77777777-7777-7777-7777-000000000009', @uHoa,    N'Haha', DATEADD(DAY, 141, @t0)),
        ('99999999-9999-9999-9999-000000000027', '77777777-7777-7777-7777-000000000010', @uPhuc,   N'Like', DATEADD(DAY, 180, @t0)),
        ('99999999-9999-9999-9999-000000000028', '77777777-7777-7777-7777-000000000012', @uTruong, N'Wow',  DATEADD(DAY, 280, @t0)),
        ('99999999-9999-9999-9999-000000000029', '77777777-7777-7777-7777-000000000013', @uPhuc,   N'Like', DATEADD(DAY, 320, @t0)),
        ('99999999-9999-9999-9999-000000000030', '77777777-7777-7777-7777-000000000013', @uMinh,   N'Like', DATEADD(DAY, 321, @t0)),
        ('99999999-9999-9999-9999-000000000031', '77777777-7777-7777-7777-000000000014', @uHa,     N'Love', DATEADD(DAY, 30, @t0)),
        ('99999999-9999-9999-9999-000000000032', '77777777-7777-7777-7777-000000000015', @uTuan,   N'Love', DATEADD(DAY, 310, @t0));

    /* ReportedContents: 2 báo cáo pending sẵn sàng test kiểm duyệt /reports (TC-20) */
    INSERT INTO community.ReportedContents (Id, TargetId, TargetType, ReportedBy, Reason, Status, CreatedAt)
    VALUES
        ('F0000007-0000-0000-0000-000000000001', '77777777-7777-7777-7777-000000000010', N'post',    @uMinh,   N'Kiểm tra lại quyền riêng tư hình ảnh trẻ nhỏ trước khi công khai rộng rãi.', N'pending',   DATEADD(DAY, 185, @t0)),
        ('F0000007-0000-0000-0000-000000000002', '88888888-8888-8888-8888-000000000019', N'comment', @uHung,   N'Bình luận trùng lặp cần rà soát.',                                           N'pending',   DATEADD(DAY, 186, @t0)),
        ('F0000007-0000-0000-0000-000000000003', '77777777-7777-7777-7777-000000000004', N'post',    @uNam,    N'Báo cáo nhầm thao tác.',                                                     N'dismissed', DATEADD(DAY, 35, @t0));

    /* -----------------------------------------------------------------
       13. community.Events (10 sự kiện — có sẵn sự kiện trong 11/2026 & 12/2026),
           EventParticipants (28), EventReminders (6), EventGalleries (10 ảnh HTTPS),
           Notifications (8)
       ----------------------------------------------------------------- */

    INSERT INTO community.Events (Id, FamilyId, Title, EventDate, Location, CreatedAt)
    VALUES
        ('AAAAAAAA-AAAA-AAAA-AAAA-000000000001', @fam,   N'Giỗ tổ họ Nguyễn Văn',
         CAST('2026-03-15T07:30:00' AS DATETIME2(3)), N'Nhà thờ họ, Thạch Thất, Hà Nội', @t0),
        ('AAAAAAAA-AAAA-AAAA-AAAA-000000000002', @fam,   N'Họp mặt đầu xuân Bính Ngọ',
         CAST('2026-02-20T18:00:00' AS DATETIME2(3)), N'Nhà ông Trường, Hà Nội',         @t0),
        ('AAAAAAAA-AAAA-AAAA-AAAA-000000000003', @fam,   N'Lễ mừng thọ cụ Lê Thị Tâm 84 tuổi',
         CAST('2026-07-30T09:00:00' AS DATETIME2(3)), N'Nhà thờ họ, Thạch Thất, Hà Nội', DATEADD(DAY, 60, @t0)),
        ('AAAAAAAA-AAAA-AAAA-AAAA-000000000004', @fam,   N'Lễ trao học bổng Quỹ khuyến học đợt 1',
         CAST('2026-08-22T08:30:00' AS DATETIME2(3)), N'Nhà văn hóa thôn, Thạch Thất',   DATEADD(DAY, 90, @t0)),
        ('AAAAAAAA-AAAA-AAAA-AAAA-000000000005', @fam,   N'Họp ban đại diện tu sửa nhà thờ họ',
         CAST('2026-11-30T09:00:00' AS DATETIME2(3)), N'Nhà thờ họ, Thạch Thất, Hà Nội', DATEADD(DAY, 290, @t0)),
        ('AAAAAAAA-AAAA-AAAA-AAAA-000000000006', @fam,   N'Lễ tạ mộ & Tổng kết cuối năm 2026',
         CAST('2026-12-20T08:00:00' AS DATETIME2(3)), N'Nhà thờ họ, Thạch Thất, Hà Nội', DATEADD(DAY, 300, @t0)),
        ('AAAAAAAA-AAAA-AAAA-AAAA-000000000007', @fam,   N'Họp mặt chi nhánh phía Nam',
         CAST('2026-12-27T11:00:00' AS DATETIME2(3)), N'Quận Bình Thạnh, TP. Hồ Chí Minh', DATEADD(DAY, 310, @t0)),
        ('AAAAAAAA-AAAA-AAAA-AAAA-000000000008', @fam,   N'Giỗ tổ họ Nguyễn Văn năm 2027',
         CAST('2027-03-25T07:30:00' AS DATETIME2(3)), N'Nhà thờ họ, Thạch Thất, Hà Nội', DATEADD(DAY, 320, @t0)),
        ('AAAAAAAA-AAAA-AAAA-AAAA-000000000009', @famLe, N'Lễ giỗ tổ họ Lê Minh — Nam Định',
         CAST('2026-12-12T08:00:00' AS DATETIME2(3)), N'Từ đường họ Lê, Nam Định',       DATEADD(DAY, 100, @t0)),
        ('AAAAAAAA-AAAA-AAAA-AAAA-000000000010', @famLe, N'Tất niên gia đình họ Lê Minh',
         CAST('2027-01-24T17:30:00' AS DATETIME2(3)), N'TP. Nam Định',                   DATEADD(DAY, 300, @t0));

    INSERT INTO community.EventReminders (Id, EventId, ReminderTime, Status, UserId, CreatedAt)
    VALUES
        ('F0000004-0000-0000-0000-000000000001', 'AAAAAAAA-AAAA-AAAA-AAAA-000000000001', '2026-03-14T07:30:00', N'sent',    NULL,    DATEADD(DAY, 14, @t0)),
        ('F0000004-0000-0000-0000-000000000002', 'AAAAAAAA-AAAA-AAAA-AAAA-000000000003', '2026-07-29T09:00:00', N'sent',    NULL,    DATEADD(DAY, 65, @t0)),
        ('F0000004-0000-0000-0000-000000000003', 'AAAAAAAA-AAAA-AAAA-AAAA-000000000005', '2026-11-29T08:00:00', N'sent',    NULL,    DATEADD(DAY, 295, @t0)),
        ('F0000004-0000-0000-0000-000000000004', 'AAAAAAAA-AAAA-AAAA-AAAA-000000000006', '2026-12-19T08:00:00', N'pending', NULL,    DATEADD(DAY, 305, @t0)),
        ('F0000004-0000-0000-0000-000000000005', 'AAAAAAAA-AAAA-AAAA-AAAA-000000000007', '2026-12-26T10:00:00', N'pending', @uHung,  DATEADD(DAY, 312, @t0)),
        ('F0000004-0000-0000-0000-000000000006', 'AAAAAAAA-AAAA-AAAA-AAAA-000000000009', '2026-12-11T08:00:00', N'pending', NULL,    DATEADD(DAY, 105, @t0));

    /* EventGalleries: Dùng file ảnh tĩnh cục bộ trong apps/web/public/media/events/ để hiển thị trực tiếp */
    INSERT INTO community.EventGalleries (Id, EventId, MediaUrl, UploadedBy, CreatedAt)
    VALUES
        ('F0000005-0000-0000-0000-000000000001', 'AAAAAAAA-AAAA-AAAA-AAAA-000000000001', N'/media/events/fc-event-gioto-1.jpg',   @uHung,   DATEADD(DAY, 15, @t0)),
        ('F0000005-0000-0000-0000-000000000002', 'AAAAAAAA-AAAA-AAAA-AAAA-000000000001', N'/media/events/fc-event-gioto-2.jpg',   @uTruong, DATEADD(DAY, 15, @t0)),
        ('F0000005-0000-0000-0000-000000000003', 'AAAAAAAA-AAAA-AAAA-AAAA-000000000001', N'/media/events/fc-event-gioto-3.jpg',   @uPhuc,   DATEADD(DAY, 16, @t0)),
        ('F0000005-0000-0000-0000-000000000004', 'AAAAAAAA-AAAA-AAAA-AAAA-000000000002', N'/media/events/fc-event-dauxuan-1.jpg', @uMai,    DATEADD(DAY, 47, @t0)),
        ('F0000005-0000-0000-0000-000000000005', 'AAAAAAAA-AAAA-AAAA-AAAA-000000000002', N'/media/events/fc-event-dauxuan-2.jpg', @uMinh,   DATEADD(DAY, 47, @t0)),
        ('F0000005-0000-0000-0000-000000000006', 'AAAAAAAA-AAAA-AAAA-AAAA-000000000003', N'/media/events/fc-event-mungtho-1.jpg', @uThao,   DATEADD(DAY, 207, @t0)),
        ('F0000005-0000-0000-0000-000000000007', 'AAAAAAAA-AAAA-AAAA-AAAA-000000000003', N'/media/events/fc-event-mungtho-2.jpg', @uNam,    DATEADD(DAY, 207, @t0)),
        ('F0000005-0000-0000-0000-000000000008', 'AAAAAAAA-AAAA-AAAA-AAAA-000000000004', N'/media/events/fc-event-hocbong-1.jpg', @uTruong, DATEADD(DAY, 230, @t0)),
        ('F0000005-0000-0000-0000-000000000009', 'AAAAAAAA-AAAA-AAAA-AAAA-000000000005', N'/media/events/fc-event-tusua-1.jpg',   @uMinh,   DATEADD(DAY, 295, @t0)),
        ('F0000005-0000-0000-0000-000000000010', 'AAAAAAAA-AAAA-AAAA-AAAA-000000000009', N'/media/events/fc-event-leminh-1.jpg',  @uTuan,   DATEADD(DAY, 110, @t0));

    INSERT INTO community.EventParticipants (Id, EventId, MemberId, RsvpStatus, CreatedAt)
    VALUES
        /* Sự kiện 1: Giỗ tổ */
        ('BBBBBBBB-BBBB-BBBB-BBBB-000000000001', 'AAAAAAAA-AAAA-AAAA-AAAA-000000000001', @mTruong, N'Going',    DATEADD(DAY, 15, @t0)),
        ('BBBBBBBB-BBBB-BBBB-BBBB-000000000002', 'AAAAAAAA-AAAA-AAAA-AAAA-000000000001', @mMai,    N'Going',    DATEADD(DAY, 15, @t0)),
        ('BBBBBBBB-BBBB-BBBB-BBBB-000000000003', 'AAAAAAAA-AAAA-AAAA-AAAA-000000000001', @mHung,   N'Maybe',    DATEADD(DAY, 16, @t0)),
        ('BBBBBBBB-BBBB-BBBB-BBBB-000000000004', 'AAAAAAAA-AAAA-AAAA-AAAA-000000000001', @mLan,    N'Declined', DATEADD(DAY, 16, @t0)),
        ('BBBBBBBB-BBBB-BBBB-BBBB-000000000007', 'AAAAAAAA-AAAA-AAAA-AAAA-000000000001', @mPhuc,   N'Going',    DATEADD(DAY, 16, @t0)),
        ('BBBBBBBB-BBBB-BBBB-BBBB-000000000008', 'AAAAAAAA-AAAA-AAAA-AAAA-000000000001', @mHoa,    N'Going',    DATEADD(DAY, 16, @t0)),
        ('BBBBBBBB-BBBB-BBBB-BBBB-000000000009', 'AAAAAAAA-AAAA-AAAA-AAAA-000000000001', @mMinh,   N'Going',    DATEADD(DAY, 16, @t0)),
        ('BBBBBBBB-BBBB-BBBB-BBBB-000000000010', 'AAAAAAAA-AAAA-AAAA-AAAA-000000000001', @mThao,   N'Going',    DATEADD(DAY, 17, @t0)),
        /* Sự kiện 2: Họp mặt đầu xuân */
        ('BBBBBBBB-BBBB-BBBB-BBBB-000000000005', 'AAAAAAAA-AAAA-AAAA-AAAA-000000000002', @mTruong, N'Going',    DATEADD(DAY, 17, @t0)),
        ('BBBBBBBB-BBBB-BBBB-BBBB-000000000006', 'AAAAAAAA-AAAA-AAAA-AAAA-000000000002', @mHung,   N'Going',    DATEADD(DAY, 17, @t0)),
        ('BBBBBBBB-BBBB-BBBB-BBBB-000000000011', 'AAAAAAAA-AAAA-AAAA-AAAA-000000000002', @mPhuc,   N'Going',    DATEADD(DAY, 17, @t0)),
        ('BBBBBBBB-BBBB-BBBB-BBBB-000000000012', 'AAAAAAAA-AAAA-AAAA-AAAA-000000000002', @mMinh,   N'Going',    DATEADD(DAY, 18, @t0)),
        /* Sự kiện 5: Họp ban đại diện tu sửa (11/2026) */
        ('BBBBBBBB-BBBB-BBBB-BBBB-000000000013', 'AAAAAAAA-AAAA-AAAA-AAAA-000000000005', @mTruong, N'Going',    DATEADD(DAY, 291, @t0)),
        ('BBBBBBBB-BBBB-BBBB-BBBB-000000000014', 'AAAAAAAA-AAAA-AAAA-AAAA-000000000005', @mPhuc,   N'Going',    DATEADD(DAY, 291, @t0)),
        ('BBBBBBBB-BBBB-BBBB-BBBB-000000000015', 'AAAAAAAA-AAAA-AAAA-AAAA-000000000005', @mMinh,   N'Going',    DATEADD(DAY, 292, @t0)),
        ('BBBBBBBB-BBBB-BBBB-BBBB-000000000016', 'AAAAAAAA-AAAA-AAAA-AAAA-000000000005', @mHanh,   N'Maybe',    DATEADD(DAY, 292, @t0)),
        /* Sự kiện 6: Lễ tạ mộ & Tổng kết cuối năm (12/2026) */
        ('BBBBBBBB-BBBB-BBBB-BBBB-000000000017', 'AAAAAAAA-AAAA-AAAA-AAAA-000000000006', @mTruong, N'Going',    DATEADD(DAY, 301, @t0)),
        ('BBBBBBBB-BBBB-BBBB-BBBB-000000000018', 'AAAAAAAA-AAAA-AAAA-AAAA-000000000006', @mMai,    N'Going',    DATEADD(DAY, 301, @t0)),
        ('BBBBBBBB-BBBB-BBBB-BBBB-000000000019', 'AAAAAAAA-AAAA-AAAA-AAAA-000000000006', @mPhuc,   N'Going',    DATEADD(DAY, 302, @t0)),
        ('BBBBBBBB-BBBB-BBBB-BBBB-000000000020', 'AAAAAAAA-AAAA-AAAA-AAAA-000000000006', @mHoa,    N'Going',    DATEADD(DAY, 302, @t0)),
        ('BBBBBBBB-BBBB-BBBB-BBBB-000000000021', 'AAAAAAAA-AAAA-AAAA-AAAA-000000000006', @mMinh,   N'Going',    DATEADD(DAY, 303, @t0)),
        ('BBBBBBBB-BBBB-BBBB-BBBB-000000000022', 'AAAAAAAA-AAAA-AAAA-AAAA-000000000006', @mThao,   N'Maybe',    DATEADD(DAY, 303, @t0)),
        ('BBBBBBBB-BBBB-BBBB-BBBB-000000000023', 'AAAAAAAA-AAAA-AAAA-AAAA-000000000006', @mHung,   N'Pending',  DATEADD(DAY, 304, @t0)),
        /* Sự kiện 7: Họp mặt phía Nam */
        ('BBBBBBBB-BBBB-BBBB-BBBB-000000000024', 'AAAAAAAA-AAAA-AAAA-AAAA-000000000007', @mHung,   N'Going',    DATEADD(DAY, 311, @t0)),
        ('BBBBBBBB-BBBB-BBBB-BBBB-000000000025', 'AAAAAAAA-AAAA-AAAA-AAAA-000000000007', @mChau,   N'Going',    DATEADD(DAY, 311, @t0)),
        ('BBBBBBBB-BBBB-BBBB-BBBB-000000000026', 'AAAAAAAA-AAAA-AAAA-AAAA-000000000007', @mAn,     N'Going',    DATEADD(DAY, 311, @t0)),
        /* Gia đình 2 */
        ('BBBBBBBB-BBBB-BBBB-BBBB-000000000027', 'AAAAAAAA-AAAA-AAAA-AAAA-000000000009', @mTuan,   N'Going',    DATEADD(DAY, 105, @t0)),
        ('BBBBBBBB-BBBB-BBBB-BBBB-000000000028', 'AAAAAAAA-AAAA-AAAA-AAAA-000000000009', @mHa,     N'Going',    DATEADD(DAY, 106, @t0));

    IF OBJECT_ID(N'community.Notifications', N'U') IS NOT NULL
    BEGIN
        INSERT INTO community.Notifications (Id, UserId, FamilyId, EventId, ReminderId, Title, Body, CreatedAt, ReadAt)
        VALUES
            ('F0000008-0000-0000-0000-000000000001', @uTruong, @fam,   'AAAAAAAA-AAAA-AAAA-AAAA-000000000005', 'F0000004-0000-0000-0000-000000000003',
             N'Nhắc lịch: Họp ban đại diện tu sửa nhà thờ họ',
             N'Sự kiện diễn ra lúc 09:00 ngày 30/11/2026 tại Nhà thờ họ, Thạch Thất, Hà Nội.', DATEADD(DAY, 325, @t0), NULL),
            ('F0000008-0000-0000-0000-000000000002', @uTruong, @fam,   'AAAAAAAA-AAAA-AAAA-AAAA-000000000001', 'F0000004-0000-0000-0000-000000000001',
             N'Nhắc lịch: Giỗ tổ họ Nguyễn Văn',
             N'Nhắc trước 1 ngày: Giỗ tổ tại Nhà thờ họ, Thạch Thất, Hà Nội.', DATEADD(DAY, 68, @t0), DATEADD(DAY, 69, @t0)),
            ('F0000008-0000-0000-0000-000000000003', @uTruong, @fam,   'AAAAAAAA-AAAA-AAAA-AAAA-000000000003', 'F0000004-0000-0000-0000-000000000002',
             N'Nhắc lịch: Lễ mừng thọ cụ Lê Thị Tâm 84 tuổi',
             N'Kính mời các chi tề tựu đông đủ tại Nhà thờ họ lúc 09:00.', DATEADD(DAY, 205, @t0), NULL),
            ('F0000008-0000-0000-0000-000000000004', @uPhuc,   @fam,   'AAAAAAAA-AAAA-AAAA-AAAA-000000000005', 'F0000004-0000-0000-0000-000000000003',
             N'Nhắc lịch: Họp ban đại diện tu sửa nhà thờ họ',
             N'Sự kiện diễn ra lúc 09:00 ngày 30/11/2026 tại Nhà thờ họ, Thạch Thất, Hà Nội.', DATEADD(DAY, 325, @t0), NULL),
            ('F0000008-0000-0000-0000-000000000005', @uMai,    @fam,   'AAAAAAAA-AAAA-AAAA-AAAA-000000000005', 'F0000004-0000-0000-0000-000000000003',
             N'Nhắc lịch: Họp ban đại diện tu sửa nhà thờ họ',
             N'Sự kiện diễn ra lúc 09:00 ngày 30/11/2026 tại Nhà thờ họ, Thạch Thất, Hà Nội.', DATEADD(DAY, 325, @t0), NULL),
            ('F0000008-0000-0000-0000-000000000006', @uHung,   @fam,   'AAAAAAAA-AAAA-AAAA-AAAA-000000000005', 'F0000004-0000-0000-0000-000000000003',
             N'Nhắc lịch: Họp ban đại diện tu sửa nhà thờ họ',
             N'Sự kiện diễn ra lúc 09:00 ngày 30/11/2026 tại Nhà thờ họ, Thạch Thất, Hà Nội.', DATEADD(DAY, 325, @t0), NULL),
            ('F0000008-0000-0000-0000-000000000007', @uMinh,   @fam,   'AAAAAAAA-AAAA-AAAA-AAAA-000000000005', 'F0000004-0000-0000-0000-000000000003',
             N'Nhắc lịch: Họp ban đại diện tu sửa nhà thờ họ',
             N'Sự kiện diễn ra lúc 09:00 ngày 30/11/2026 tại Nhà thờ họ, Thạch Thất, Hà Nội.', DATEADD(DAY, 325, @t0), NULL),
            ('F0000008-0000-0000-0000-000000000008', @uTuan,   @famLe, 'AAAAAAAA-AAAA-AAAA-AAAA-000000000009', 'F0000004-0000-0000-0000-000000000006',
             N'Nhắc lịch: Lễ giỗ tổ họ Lê Minh — Nam Định',
             N'Sự kiện diễn ra lúc 08:00 ngày 12/12/2026 tại Từ đường họ Lê, Nam Định.', DATEADD(DAY, 325, @t0), NULL);
    END;

    /* -----------------------------------------------------------------
       14. heritage.Items (16 tư liệu — đủ phân trang & đủ 3 loại)
       Tất cả MediaUrl đều dùng URL HTTPS hợp lệ để hiển thị trực tiếp
       trên Heritage.jsx (ảnh thật & PDF mẫu mở được trên trình duyệt).
       ----------------------------------------------------------------- */

    INSERT INTO heritage.Items
        (Id, FamilyId, CreatedByUserId, Type, Title, Description, Content, MediaUrl, CreatedAt)
    VALUES
        /* 7 tư liệu gốc (dùng file ảnh .jpg và tài liệu .pdf thật trong apps/web/public/media/heritage/) */
        ('EEEEEEEE-EEEE-EEEE-EEEE-000000000001', @fam, @uTruong, N'document',
         N'Gia phả họ Nguyễn Văn bản scan 1998',
         N'Bản scan cuốn gia phả viết tay, 42 trang.',
         N'Cuốn gia phả do cụ Nguyễn Văn Cẩn chép tay năm 1998, ghi lại bảy đời kể từ cụ tổ Nguyễn Văn Đạt tại xã Chàng Sơn, huyện Thạch Thất, Hà Nội. Trong gia phả ghi chép đầy đủ ngày giỗ tổ tháng Ba âm lịch và quy ước giữ gìn nghề mộc truyền thống.',
         N'/media/heritage/gia-pha-1998.pdf',
         DATEADD(DAY, 10, @t0)),

        ('EEEEEEEE-EEEE-EEEE-EEEE-000000000002', @fam, @uTruong, N'document',
         N'Sắc phong thời Nguyễn',
         N'Tư liệu ảnh chụp sắc phong lưu giữ tại nhà thờ họ.',
         N'Bản sao sắc phong ban cho cụ tổ họ Nguyễn Văn vì có công đóng góp xây dựng đình làng và truyền dạy nghề thủ công cho dân trong vùng.',
         N'/media/heritage/fc-heritage-sac-phong.jpg',
         DATEADD(DAY, 11, @t0)),

        ('EEEEEEEE-EEEE-EEEE-EEEE-000000000003', @fam, @uMai, N'story',
         N'Chuyện cụ Cẩn dựng nhà thờ họ',
         N'Lời kể của bà Lê Thị Tâm, ghi lại năm 2024.',
         N'Năm 1975 cụ Cẩn trở về làng, góp gỗ và công của cả chi trưởng lẫn chi thứ để dựng lại nhà thờ họ trên nền cũ. Công việc kéo dài hai mùa, tới giỗ tổ năm 1977 mới xong phần mái. Các cột chính bằng gỗ lim được chạm khắc tinh xảo bởi chính tay các nghệ nhân trong dòng họ. Từ đó nhà thờ trở thành nơi hội tụ con cháu mỗi dịp giỗ tổ tháng Ba âm lịch.',
         NULL,
         DATEADD(DAY, 13, @t0)),

        ('EEEEEEEE-EEEE-EEEE-EEEE-000000000004', @fam, @uHung, N'story',
         N'Nghề mộc truyền trong họ',
         N'Ghi chép về nghề mộc ba đời tại Thạch Thất.',
         N'Nghề mộc theo họ Nguyễn Văn từ đời cụ tổ. Cụ Cẩn học nghề năm mười bốn tuổi, sau truyền cho con cháu trong chi trưởng và chi thứ. Tới nay trong họ còn hai xưởng mộc ở Thạch Thất, trong đó xưởng mộc mỹ nghệ Phúc An của chú Nguyễn Văn Phúc vẫn giữ kỹ thuật mộng gỗ cổ truyền không dùng đinh sắt.',
         NULL,
         DATEADD(DAY, 14, @t0)),

        ('EEEEEEEE-EEEE-EEEE-EEEE-000000000005', @fam, @uHung, N'photo',
         N'Giỗ tổ năm 2025 — chụp tập thể',
         N'Ảnh chụp đại gia đình 4 thế hệ trước sân nhà thờ họ.',
         NULL,
         N'/media/heritage/fc-heritage-gioto-2025.jpg',
         DATEADD(DAY, 12, @t0)),

        ('EEEEEEEE-EEEE-EEEE-EEEE-000000000006', @fam, @uHung, N'photo',
         N'Nhà thờ họ sau khi tu sửa',
         N'Ảnh chụp mặt tiền nhà thờ họ Nguyễn Văn năm 2024.',
         NULL,
         N'/media/heritage/fc-heritage-nha-tho-2024.jpg',
         DATEADD(DAY, 12, @t0)),

        ('EEEEEEEE-EEEE-EEEE-EEEE-000000000007', @fam, @uLan, N'photo',
         N'Bộ đục chạm của cụ Cẩn',
         N'Bộ dụng cụ nghề mộc hơn 60 năm tuổi còn giữ tại nhà thờ họ.',
         NULL,
         N'/media/heritage/fc-heritage-bo-duc-cham.jpg',
         DATEADD(DAY, 18, @t0)),

        /* 9 tư liệu mở rộng để test phân trang & làm giàu dữ liệu AI RAG */
        ('EEEEEEEE-EEEE-EEEE-EEEE-000000000008', @fam, @uPhuc, N'story',
         N'Quy ước Quỹ khuyến học họ Nguyễn Văn',
         N'Lịch sử thành lập và mục đích Quỹ khuyến học từ năm 2010.',
         N'Quỹ khuyến học họ Nguyễn Văn được ông Nguyễn Văn Trường và ông Nguyễn Văn Phúc khởi xướng vào năm 2010 nhằm động viên tinh thần hiếu học của con cháu. Hằng năm vào tháng Tám, ban khuyến học trao thưởng cho các cháu đạt giải cấp huyện, cấp tỉnh và đỗ đại học. Nhờ đó thế hệ thứ ba trong họ có nhiều kỹ sư, bác sĩ và chuyên gia tài chính thành đạt.',
         NULL,
         DATEADD(DAY, 35, @t0)),

        ('EEEEEEEE-EEEE-EEEE-EEEE-000000000009', @fam, @uMinh, N'document',
         N'Bản vẽ kiến trúc tu sửa nhà thờ họ 2026',
         N'Hồ sơ kỹ thuật cải tạo sân gạch bát tràng và cổng tam quan.',
         N'Hồ sơ do kỹ sư Nguyễn Văn Minh lập tháng 10/2026, bao gồm mặt bằng sân 120 mét vuông, hệ thống thoát nước mưa và phương án bảo tồn nguyên trạng hệ vì kèo gỗ lim năm 1977.',
         N'/media/heritage/ban-ve-tu-sua-2026.pdf',
         DATEADD(DAY, 48, @t0)),

        ('EEEEEEEE-EEEE-EEEE-EEEE-000000000010', @fam, @uThao, N'story',
         N'Ký ức những mùa Tết xưa bên bếp lửa bà Tâm',
         N'Bài viết kỷ niệm của cháu Nguyễn Thị Thảo.',
         N'Mỗi dịp 28 Tết, cả ba chi lại quây quần tại sân nhà ông bà nội ở Thạch Thất rửa lá dong, đãi đỗ xanh và nấu nồi bánh chưng suốt đêm giao thừa. Bà Lê Thị Tâm luôn dặn con cháu dù đi làm ăn xa ở TP.HCM, Đà Nẵng hay Hải Phòng cũng phải giữ nếp kính trên nhường dưới và thương yêu đùm bọc nhau.',
         NULL,
         DATEADD(DAY, 70, @t0)),

        ('EEEEEEEE-EEEE-EEEE-EEEE-000000000011', @fam, @uPhuc, N'photo',
         N'Hoành phi câu đối gỗ gụ tại chính điện',
         N'Bức đại tự "Đức Lưu Quang" sơn son thếp vàng.',
         NULL,
         N'/media/heritage/fc-heritage-hoanh-phi.jpg',
         DATEADD(DAY, 85, @t0)),

        ('EEEEEEEE-EEEE-EEEE-EEEE-000000000012', @fam, @uTruong, N'document',
         N'Hương ước và gia huấn dòng họ Nguyễn Văn',
         N'Tám điều răn dạy về hiếu nghĩa, giữ nghề và đoàn kết.',
         N'Gia huấn nhấn mạnh bốn chữ "Hiếu - Lễ - Tín - Cần": con cháu phải hiếu thảo với ông bà cha mẹ, giữ lễ nghĩa trong xưng hô vai vế, giữ chữ tín trong nghề mộc truyền thống và cần cù học tập.',
         N'/media/heritage/huong-uoc-gia-huan.pdf',
         DATEADD(DAY, 100, @t0)),

        ('EEEEEEEE-EEEE-EEEE-EEEE-000000000013', @fam, @uNam, N'photo',
         N'Lễ mừng thọ cụ Lê Thị Tâm 84 tuổi',
         N'Khoảnh khắc cụ Tâm chụp ảnh cùng con cháu và hai chắt nội ngoại.',
         NULL,
         N'/media/heritage/fc-heritage-mung-tho.jpg',
         DATEADD(DAY, 208, @t0)),

        ('EEEEEEEE-EEEE-EEEE-EEEE-000000000014', @fam, @uHoa, N'photo',
         N'Xưởng mộc mỹ nghệ Phúc An — Chi thứ',
         N'Không gian chế tác nội thất gỗ cổ truyền tại Thạch Thất.',
         NULL,
         N'/media/heritage/fc-heritage-xuong-moc.jpg',
         DATEADD(DAY, 215, @t0)),

        /* Di sản cho Gia đình 2: Họ Lê Minh — Nam Định */
        ('EEEEEEEE-EEEE-EEEE-EEEE-000000000015', @famLe, @uTuan, N'story',
         N'Nguồn gốc họ Lê Minh vùng biển Nam Định',
         N'Ghi chép truyền thống khai khẩn đất nông nghiệp của dòng họ.',
         N'Họ Lê Minh định cư tại Nam Định từ cuối thế kỷ 19, nổi tiếng với nghề trồng lúa đặc sản và tinh thần hiếu học. Từ đường họ Lê được tu bổ khang trang năm 2015 nhờ sự chung tay của hai chi Nam Định và TP.HCM.',
         NULL,
         DATEADD(DAY, 35, @t0)),

        ('EEEEEEEE-EEEE-EEEE-EEEE-000000000016', @famLe, @uHa, N'photo',
         N'Từ đường họ Lê Minh tại Nam Định',
         N'Ảnh chụp từ đường nhân dịp giỗ tổ cuối năm.',
         NULL,
         N'/media/heritage/fc-heritage-leminh.jpg',
         DATEADD(DAY, 40, @t0));

    /* -----------------------------------------------------------------
       15. heritage.Honors (10 danh hiệu kèm file ảnh/minh chứng thành tựu)
       ----------------------------------------------------------------- */

    INSERT INTO heritage.Honors (Id, MemberId, Title, Description, DateAwarded, CreatedAt)
    VALUES
        ('F0000006-0000-0000-0000-000000000001', @mOng,    N'Người gìn giữ gia phả',            N'Có công chép tay và bảo quản cuốn gia phả dòng họ suốt nhiều thập kỷ. [Minh chứng: /media/honors/fc-honor-giapha.jpg]',      '1998-01-01', @t0),
        ('F0000006-0000-0000-0000-000000000002', @mOng,    N'Nghệ nhân mộc tiêu biểu',          N'Truyền dạy nghề mộc truyền thống cho ba thế hệ con cháu. [Minh chứng: /media/honors/fc-honor-nghenhan.jpg]',                 '2005-03-15', DATEADD(DAY, 2, @t0)),
        ('F0000006-0000-0000-0000-000000000003', @mTruong, N'Nhà giáo ưu tú của dòng họ',       N'Hơn 30 năm cống hiến cho sự nghiệp trồng người tại Thạch Thất. [Minh chứng: /media/honors/fc-honor-nhagiao.jpg]',           '2020-11-20', DATEADD(DAY, 5, @t0)),
        ('F0000006-0000-0000-0000-000000000004', @mTruong, N'Người sáng lập Quỹ khuyến học',    N'Khởi xướng và điều hành Quỹ khuyến học họ Nguyễn Văn từ năm 2010. [Minh chứng: /media/honors/fc-honor-khuyenhoc.jpg]',      '2022-08-20', DATEADD(DAY, 6, @t0)),
        ('F0000006-0000-0000-0000-000000000005', @mPhuc,   N'Bàn tay vàng làng nghề Thạch Thất',N'Đạt giải thưởng sản phẩm gỗ mỹ nghệ truyền thống cấp thành phố. [Minh chứng: /media/honors/fc-honor-bantayvang.jpg]',       '2021-10-10', DATEADD(DAY, 7, @t0)),
        ('F0000006-0000-0000-0000-000000000006', @mHung,   N'Gương mặt công nghệ trẻ tiêu biểu',N'Số hóa gia phả và xây dựng hệ thống quản trị dòng họ FamilyConnect. [Minh chứng: /media/honors/fc-honor-congnghe.jpg]',     '2025-03-15', DATEADD(DAY, 10, @t0)),
        ('F0000006-0000-0000-0000-000000000007', @mThao,   N'Bác sĩ trẻ tận tâm',               N'Đóng góp tích cực trong công tác chăm sóc sức khỏe cộng đồng. [Minh chứng: /media/honors/fc-honor-bacsi.jpg]',              '2024-02-27', DATEADD(DAY, 11, @t0)),
        ('F0000006-0000-0000-0000-000000000008', @mMinh,   N'Kỹ sư tình nguyện vì dòng họ',     N'Thiết kế miễn phí hồ sơ tu sửa nhà thờ họ và cổng tam quan. [Minh chứng: /media/honors/fc-honor-kysu.jpg]',                 '2026-10-20', DATEADD(DAY, 290, @t0)),
        ('F0000006-0000-0000-0000-000000000009', @mKhai,   N'Bậc tiền nhân khai lập chi họ',    N'Có công xây dựng và gắn kết họ Lê Minh tại Nam Định.',                                                                      '2015-05-01', DATEADD(DAY, 15, @t0)),
        ('F0000006-0000-0000-0000-000000000010', @mHa,     N'Sinh viên tốt nghiệp xuất sắc',    N'Đạt bằng xuất sắc Đại học Ngoại thương, gương sáng cho thế hệ trẻ.',                                                        '2024-07-15', DATEADD(DAY, 20, @t0));

    /* -----------------------------------------------------------------
       16. reports.AuditLog (10 bản ghi kiểm toán)
       ----------------------------------------------------------------- */

    INSERT INTO reports.AuditLog (Id, UserId, Action, CreatedAt)
    VALUES
        ('CCCCCCCC-CCCC-CCCC-CCCC-000000000001', @uTruong, N'core.Families: tạo gia đình Họ Nguyễn Văn — Thạch Thất',          @t0),
        ('CCCCCCCC-CCCC-CCCC-CCCC-000000000002', @uTruong, N'core.MemberVerifications: duyệt Nguyễn Văn Hùng',                DATEADD(DAY, 4, @t0)),
        ('CCCCCCCC-CCCC-CCCC-CCCC-000000000003', @uHung,   N'heritage.Items: tải lên ảnh giỗ tổ 2025',                        DATEADD(DAY, 12, @t0)),
        ('CCCCCCCC-CCCC-CCCC-CCCC-000000000004', NULL,     N'system: chạy sao lưu cơ sở dữ liệu định kỳ',                     DATEADD(DAY, 20, @t0)),
        ('CCCCCCCC-CCCC-CCCC-CCCC-000000000005', @uPhuc,   N'core.MemberVerifications: duyệt Nguyễn Văn Minh',                DATEADD(DAY, 6, @t0)),
        ('CCCCCCCC-CCCC-CCCC-CCCC-000000000006', @uTruong, N'core.SystemConfigs: cập nhật cấu hình site.theme = forest',      DATEADD(DAY, 15, @t0)),
        ('CCCCCCCC-CCCC-CCCC-CCCC-000000000007', @uPhuc,   N'community.Posts: đăng thông báo kế hoạch tu sửa nhà thờ họ',     DATEADD(DAY, 25, @t0)),
        ('CCCCCCCC-CCCC-CCCC-CCCC-000000000008', @uTruong, N'community.ReportedContents: bỏ qua báo cáo nhầm thao tác',       DATEADD(DAY, 35, @t0)),
        ('CCCCCCCC-CCCC-CCCC-CCCC-000000000009', @uTuan,   N'core.Families: khởi tạo dữ liệu gia đình Họ Lê Minh — Nam Định', DATEADD(DAY, 10, @t0)),
        ('CCCCCCCC-CCCC-CCCC-CCCC-000000000010', NULL,     N'worker: gửi nhắc lịch sự kiện họp ban đại diện tu sửa',          DATEADD(DAY, 325, @t0));

    COMMIT TRANSACTION;
    PRINT N'01_seed.sql (Large Test Seed): da chen xong toan bo du lieu mau.';
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0
        ROLLBACK TRANSACTION;
    PRINT N'01_seed.sql: loi, da rollback toan bo.';
    THROW;
END CATCH
GO


/* ---------------------------------------------------------------------
   17. Đối chiếu số dòng sau khi seed
   --------------------------------------------------------------------- */

SELECT N'core.Users'                  AS BangDuLieu, COUNT(*) AS SoDong FROM core.Users                 WHERE CAST(UserId AS CHAR(36)) LIKE '11111111-%'
UNION ALL SELECT N'core.Families',                   COUNT(*) FROM core.Families                        WHERE CAST(Id AS CHAR(36)) LIKE '22222222-%'
UNION ALL SELECT N'core.Branches',                   COUNT(*) FROM core.Branches                        WHERE CAST(Id AS CHAR(36)) LIKE '33333333-%'
UNION ALL SELECT N'core.MemberVerifications',        COUNT(*) FROM core.MemberVerifications             WHERE CAST(Id AS CHAR(36)) LIKE 'DDDDDDDD-%'
UNION ALL SELECT N'genealogy.Members',               COUNT(*) FROM genealogy.Members                    WHERE CAST(Id AS CHAR(36)) LIKE '44444444-%'
UNION ALL SELECT N'genealogy.Educations',            COUNT(*) FROM genealogy.Educations                 WHERE CAST(Id AS CHAR(36)) LIKE '45555555-%'
UNION ALL SELECT N'genealogy.WorkHistories',         COUNT(*) FROM genealogy.WorkHistories              WHERE CAST(Id AS CHAR(36)) LIKE '46666666-%' OR CAST(Id AS CHAR(36)) LIKE 'F0000002-%'
UNION ALL SELECT N'genealogy.ParentChild',           COUNT(*) FROM genealogy.ParentChild                WHERE CAST(Id AS CHAR(36)) LIKE '55555555-%'
UNION ALL SELECT N'genealogy.Marriages',             COUNT(*) FROM genealogy.Marriages                  WHERE CAST(Id AS CHAR(36)) LIKE '66666666-%'
UNION ALL SELECT N'community.Posts',                 COUNT(*) FROM community.Posts                      WHERE CAST(Id AS CHAR(36)) LIKE '77777777-%'
UNION ALL SELECT N'community.PostMedia',             COUNT(*) FROM community.PostMedia                  WHERE CAST(Id AS CHAR(36)) LIKE 'F0000003-%'
UNION ALL SELECT N'community.Comments',              COUNT(*) FROM community.Comments                   WHERE CAST(Id AS CHAR(36)) LIKE '88888888-%'
UNION ALL SELECT N'community.Reactions',             COUNT(*) FROM community.Reactions                  WHERE CAST(Id AS CHAR(36)) LIKE '99999999-%'
UNION ALL SELECT N'community.ReportedContents',      COUNT(*) FROM community.ReportedContents           WHERE CAST(Id AS CHAR(36)) LIKE 'F0000007-%'
UNION ALL SELECT N'community.Events',                COUNT(*) FROM community.Events                     WHERE CAST(Id AS CHAR(36)) LIKE 'AAAAAAAA-%'
UNION ALL SELECT N'community.EventParticipants',     COUNT(*) FROM community.EventParticipants          WHERE CAST(Id AS CHAR(36)) LIKE 'BBBBBBBB-%'
UNION ALL SELECT N'community.EventReminders',        COUNT(*) FROM community.EventReminders             WHERE CAST(Id AS CHAR(36)) LIKE 'F0000004-%'
UNION ALL SELECT N'community.EventGalleries',        COUNT(*) FROM community.EventGalleries             WHERE CAST(Id AS CHAR(36)) LIKE 'F0000005-%'
UNION ALL SELECT N'heritage.Items',                  COUNT(*) FROM heritage.Items                       WHERE CAST(Id AS CHAR(36)) LIKE 'EEEEEEEE-%'
UNION ALL SELECT N'heritage.Honors',                 COUNT(*) FROM heritage.Honors                      WHERE CAST(Id AS CHAR(36)) LIKE 'F0000006-%'
UNION ALL SELECT N'reports.AuditLog',                COUNT(*) FROM reports.AuditLog                     WHERE CAST(Id AS CHAR(36)) LIKE 'CCCCCCCC-%';
GO
