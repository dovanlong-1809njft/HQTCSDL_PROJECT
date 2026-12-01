/* =====================================================================
   database/seed/01_seed.sql
   Dữ liệu mẫu FamilyConnect — 100% khóa chính tự sinh bởi SQL Server
   (NEWSEQUENTIALID() trên các bảng chính và NEWID() trên heritage.Items)
   =====================================================================
   Chạy SAU CÙNG, khi toàn bộ script trong database/schema/, views/,
   procedures/, triggers/ đã hoàn tất.

   Tài khoản demo sau khi chạy (mật khẩu: 12345678):
     - Admin:       truong@example.invalid (Họ Nguyễn Văn)
     - Trưởng chi:  phuc@example.invalid   (Họ Nguyễn Văn - Chi thứ)
     - Trưởng họ:   tuan@example.invalid   (Họ Lê Minh - Nam Định)
     - Thành viên:  mai, hung, hoa, minh, thao, nam, an, ha (@example.invalid)
     - Guest:       khanh@example.invalid (có yêu cầu pending sẵn để duyệt),
                    linh@example.invalid  (chưa liên kết để test tìm hồ sơ)
     - Bị khóa:     lan@example.invalid   (IsActive = 0)

   Nếu chạy trực tiếp trong SSMS: bật SQLCMD Mode và thêm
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
   2. Khai báo biến nhận ID tự sinh & mốc thời gian
   --------------------------------------------------------------------- */

DECLARE
    /* Tài khoản (14) */
    @uTruong    UNIQUEIDENTIFIER, @uMai       UNIQUEIDENTIFIER, @uHung      UNIQUEIDENTIFIER,
    @uLan       UNIQUEIDENTIFIER, @uPhuc      UNIQUEIDENTIFIER, @uHoa       UNIQUEIDENTIFIER,
    @uMinh      UNIQUEIDENTIFIER, @uThao      UNIQUEIDENTIFIER, @uNam       UNIQUEIDENTIFIER,
    @uAn        UNIQUEIDENTIFIER, @uKhanh     UNIQUEIDENTIFIER, @uLinh      UNIQUEIDENTIFIER,
    @uTuan      UNIQUEIDENTIFIER, @uHa        UNIQUEIDENTIFIER,

    /* Gia đình (2) & Chi nhánh (5) */
    @fam        UNIQUEIDENTIFIER, @famLe      UNIQUEIDENTIFIER,
    @brTruong   UNIQUEIDENTIFIER, @brThu      UNIQUEIDENTIFIER, @brBa       UNIQUEIDENTIFIER,
    @brLeND     UNIQUEIDENTIFIER, @brLeHCM    UNIQUEIDENTIFIER,

    /* Thành viên (22) */
    @mOng       UNIQUEIDENTIFIER, @mBa        UNIQUEIDENTIFIER, @mTruong    UNIQUEIDENTIFIER,
    @mMai       UNIQUEIDENTIFIER, @mHung      UNIQUEIDENTIFIER, @mLan       UNIQUEIDENTIFIER,
    @mPhuc      UNIQUEIDENTIFIER, @mHoa       UNIQUEIDENTIFIER, @mHanh      UNIQUEIDENTIFIER,
    @mDuc       UNIQUEIDENTIFIER, @mChau      UNIQUEIDENTIFIER, @mMinh      UNIQUEIDENTIFIER,
    @mThao      UNIQUEIDENTIFIER, @mNam       UNIQUEIDENTIFIER, @mKhanh     UNIQUEIDENTIFIER,
    @mAn        UNIQUEIDENTIFIER, @mKhoi      UNIQUEIDENTIFIER, @mKhai      UNIQUEIDENTIFIER,
    @mBinh      UNIQUEIDENTIFIER, @mTuan      UNIQUEIDENTIFIER, @mNgoc      UNIQUEIDENTIFIER,
    @mHa        UNIQUEIDENTIFIER,

    /* Bài viết (15) & bình luận cần gắn báo cáo */
    @p1  UNIQUEIDENTIFIER, @p2  UNIQUEIDENTIFIER, @p3  UNIQUEIDENTIFIER, @p4  UNIQUEIDENTIFIER, @p5  UNIQUEIDENTIFIER,
    @p6  UNIQUEIDENTIFIER, @p7  UNIQUEIDENTIFIER, @p8  UNIQUEIDENTIFIER, @p9  UNIQUEIDENTIFIER, @p10 UNIQUEIDENTIFIER,
    @p11 UNIQUEIDENTIFIER, @p12 UNIQUEIDENTIFIER, @p13 UNIQUEIDENTIFIER, @p14 UNIQUEIDENTIFIER, @p15 UNIQUEIDENTIFIER,
    @c19 UNIQUEIDENTIFIER,

    /* Sự kiện (10) & Nhắc lịch cần gắn thông báo */
    @e1 UNIQUEIDENTIFIER, @e2 UNIQUEIDENTIFIER, @e3 UNIQUEIDENTIFIER, @e4 UNIQUEIDENTIFIER, @e5  UNIQUEIDENTIFIER,
    @e6 UNIQUEIDENTIFIER, @e7 UNIQUEIDENTIFIER, @e8 UNIQUEIDENTIFIER, @e9 UNIQUEIDENTIFIER, @e10 UNIQUEIDENTIFIER,
    @rem1 UNIQUEIDENTIFIER, @rem2 UNIQUEIDENTIFIER, @rem3 UNIQUEIDENTIFIER, @rem6 UNIQUEIDENTIFIER,

    /* Thời điểm gốc và chuỗi PasswordHash (mật khẩu 12345678) */
    @t0         DATETIME2(3)     = CASE
                                       WHEN SYSUTCDATETIME() < CAST('2026-11-27T00:00:00' AS DATETIME2(3))
                                           THEN DATEADD(DAY, -330, CAST(SYSUTCDATETIME() AS DATETIME2(3)))
                                       ELSE CAST('2026-01-05T08:00:00' AS DATETIME2(3))
                                   END,
    @seedHash   NVARCHAR(255)    = N'$argon2id$v=19$m=65536,t=3,p=4$Vw0uRIPiTbseiMW0SJQkTw$qEjQQCJMiJrGGnTrXbNGuQQ2560nhaUSdcY8TMZG57E';

BEGIN TRY
    BEGIN TRANSACTION;

    /* -----------------------------------------------------------------
       3. Dọn dữ liệu mẫu cũ theo khóa nghiệp vụ (tương thích cả bản seed cũ & mới)
       ----------------------------------------------------------------- */

    DECLARE @OldUsers TABLE (UserId UNIQUEIDENTIFIER PRIMARY KEY);
    INSERT INTO @OldUsers (UserId)
    SELECT UserId
    FROM core.Users
    WHERE Email IN (
        N'truong@example.invalid', N'mai@example.invalid',  N'hung@example.invalid',
        N'lan@example.invalid',    N'phuc@example.invalid', N'hoa@example.invalid',
        N'minh@example.invalid',   N'thao@example.invalid', N'nam@example.invalid',
        N'an@example.invalid',     N'khanh@example.invalid',N'linh@example.invalid',
        N'tuan@example.invalid',   N'ha@example.invalid'
    );

    DECLARE @OldFamilies TABLE (Id UNIQUEIDENTIFIER PRIMARY KEY);
    INSERT INTO @OldFamilies (Id)
    SELECT Id
    FROM core.Families
    WHERE Name IN (N'Họ Nguyễn Văn — Thạch Thất', N'Họ Lê Minh — Nam Định');

    DECLARE @OldMembers TABLE (Id UNIQUEIDENTIFIER PRIMARY KEY);
    INSERT INTO @OldMembers (Id)
    SELECT Id
    FROM genealogy.Members
    WHERE FamilyId IN (SELECT Id FROM @OldFamilies)
       OR UserId   IN (SELECT UserId FROM @OldUsers);

    DECLARE @OldPosts TABLE (Id UNIQUEIDENTIFIER PRIMARY KEY);
    INSERT INTO @OldPosts (Id)
    SELECT Id
    FROM community.Posts
    WHERE FamilyId IN (SELECT Id FROM @OldFamilies)
       OR UserId   IN (SELECT UserId FROM @OldUsers);

    DECLARE @OldComments TABLE (Id UNIQUEIDENTIFIER PRIMARY KEY);
    INSERT INTO @OldComments (Id)
    SELECT Id
    FROM community.Comments
    WHERE PostId IN (SELECT Id FROM @OldPosts)
       OR UserId IN (SELECT UserId FROM @OldUsers);

    DECLARE @OldEvents TABLE (Id UNIQUEIDENTIFIER PRIMARY KEY);
    INSERT INTO @OldEvents (Id)
    SELECT Id
    FROM community.Events
    WHERE FamilyId IN (SELECT Id FROM @OldFamilies);

    IF OBJECT_ID(N'community.Notifications', N'U') IS NOT NULL
        DELETE FROM community.Notifications
        WHERE FamilyId IN (SELECT Id FROM @OldFamilies)
           OR UserId   IN (SELECT UserId FROM @OldUsers)
           OR EventId  IN (SELECT Id FROM @OldEvents);

    IF OBJECT_ID(N'community.DeviceTokens', N'U') IS NOT NULL
        DELETE FROM community.DeviceTokens
        WHERE UserId IN (SELECT UserId FROM @OldUsers);

    IF OBJECT_ID(N'reports.AiChatMessages', N'U') IS NOT NULL
        DELETE FROM reports.AiChatMessages
        WHERE FamilyId IN (SELECT Id FROM @OldFamilies)
           OR UserId   IN (SELECT UserId FROM @OldUsers);

    IF OBJECT_ID(N'heritage.KnowledgeChunks', N'U') IS NOT NULL
        DELETE FROM heritage.KnowledgeChunks
        WHERE FamilyId IN (SELECT Id FROM @OldFamilies);

    DELETE FROM heritage.Honors
    WHERE MemberId IN (SELECT Id FROM @OldMembers);

    DELETE FROM heritage.Items
    WHERE FamilyId        IN (SELECT Id FROM @OldFamilies)
       OR CreatedByUserId IN (SELECT UserId FROM @OldUsers);

    DELETE FROM community.ReportedContents
    WHERE ReportedBy IN (SELECT UserId FROM @OldUsers)
       OR TargetId   IN (SELECT Id FROM @OldPosts)
       OR TargetId   IN (SELECT Id FROM @OldComments);

    DELETE FROM community.EventGalleries
    WHERE EventId    IN (SELECT Id FROM @OldEvents)
       OR UploadedBy IN (SELECT UserId FROM @OldUsers);

    DELETE FROM community.EventReminders
    WHERE EventId IN (SELECT Id FROM @OldEvents)
       OR UserId  IN (SELECT UserId FROM @OldUsers);

    DELETE FROM community.EventParticipants
    WHERE EventId  IN (SELECT Id FROM @OldEvents)
       OR MemberId IN (SELECT Id FROM @OldMembers);

    DELETE FROM community.Events
    WHERE Id IN (SELECT Id FROM @OldEvents);

    IF OBJECT_ID(N'community.CommentReactions', N'U') IS NOT NULL
        DELETE FROM community.CommentReactions
        WHERE CommentId IN (SELECT Id FROM @OldComments)
           OR UserId    IN (SELECT UserId FROM @OldUsers);

    DELETE FROM community.Comments
    WHERE Id IN (SELECT Id FROM @OldComments);

    DELETE FROM community.Reactions
    WHERE PostId IN (SELECT Id FROM @OldPosts)
       OR UserId IN (SELECT UserId FROM @OldUsers);

    DELETE FROM community.PostMedia
    WHERE PostId IN (SELECT Id FROM @OldPosts);

    DELETE FROM community.Posts
    WHERE Id IN (SELECT Id FROM @OldPosts);

    DELETE FROM genealogy.WorkHistories
    WHERE MemberId IN (SELECT Id FROM @OldMembers);

    DELETE FROM genealogy.Educations
    WHERE MemberId IN (SELECT Id FROM @OldMembers);

    DELETE FROM core.SystemConfigs
    WHERE ConfigKey IN (
        'demo.directory.enabled',
        'demo.family.display_name',
        'site.name',
        'site.theme',
        'auth.allow_registration',
        'ai.rag.top_k_default'
    );

    DELETE FROM reports.AuditLog
    WHERE UserId IN (SELECT UserId FROM @OldUsers)
       OR (UserId IS NULL AND Action IN (
            N'system: chạy sao lưu cơ sở dữ liệu định kỳ',
            N'worker: gửi nhắc lịch sự kiện họp ban đại diện tu sửa'
          ))
       OR CAST(Id AS CHAR(36)) LIKE 'CCCCCCCC-%';

    DELETE FROM genealogy.Marriages
    WHERE Spouse1Id IN (SELECT Id FROM @OldMembers)
       OR Spouse2Id IN (SELECT Id FROM @OldMembers);

    DELETE FROM genealogy.ParentChild
    WHERE ParentId IN (SELECT Id FROM @OldMembers)
       OR ChildId  IN (SELECT Id FROM @OldMembers);

    IF OBJECT_ID(N'genealogy.MemberClosure', N'U') IS NOT NULL
        DELETE FROM genealogy.MemberClosure
        WHERE AncestorId   IN (SELECT Id FROM @OldMembers)
           OR DescendantId IN (SELECT Id FROM @OldMembers);

    DELETE FROM core.MemberVerifications
    WHERE UserId   IN (SELECT UserId FROM @OldUsers)
       OR MemberId IN (SELECT Id FROM @OldMembers);

    DELETE FROM genealogy.Members
    WHERE Id IN (SELECT Id FROM @OldMembers);

    DELETE FROM core.Branches
    WHERE FamilyId IN (SELECT Id FROM @OldFamilies);

    DELETE FROM core.Families
    WHERE Id IN (SELECT Id FROM @OldFamilies);

    DELETE FROM core.Users
    WHERE UserId IN (SELECT UserId FROM @OldUsers);

    /* -----------------------------------------------------------------
       4. core.Users (14 tài khoản — UserId tự cấp bằng NEWSEQUENTIALID())
       ----------------------------------------------------------------- */

    INSERT INTO core.Users (Email, PasswordHash, FullName, Role, IsActive, CreatedAt)
    VALUES
        (N'truong@example.invalid', @seedHash, N'Nguyễn Văn Trường', N'admin',       1, @t0),
        (N'mai@example.invalid',    @seedHash, N'Trần Thị Mai',      N'member',      1, DATEADD(DAY, 1, @t0)),
        (N'hung@example.invalid',   @seedHash, N'Nguyễn Văn Hùng',   N'member',      1, DATEADD(DAY, 2, @t0)),
        (N'lan@example.invalid',    @seedHash, N'Nguyễn Thị Lan',    N'member',      0, DATEADD(DAY, 3, @t0)),
        (N'phuc@example.invalid',   @seedHash, N'Nguyễn Văn Phúc',   N'family_head', 1, DATEADD(DAY, 4, @t0)),
        (N'hoa@example.invalid',    @seedHash, N'Phạm Thị Hoa',      N'member',      1, DATEADD(DAY, 4, @t0)),
        (N'minh@example.invalid',   @seedHash, N'Nguyễn Văn Minh',   N'member',      1, DATEADD(DAY, 5, @t0)),
        (N'thao@example.invalid',   @seedHash, N'Nguyễn Thị Thảo',   N'member',      1, DATEADD(DAY, 5, @t0)),
        (N'nam@example.invalid',    @seedHash, N'Đỗ Hoàng Nam',      N'member',      1, DATEADD(DAY, 6, @t0)),
        (N'an@example.invalid',     @seedHash, N'Nguyễn Gia An',     N'member',      1, DATEADD(DAY, 6, @t0)),
        (N'khanh@example.invalid',  @seedHash, N'Nguyễn Quốc Khánh', N'guest',       1, DATEADD(DAY, 7, @t0)),
        (N'linh@example.invalid',   @seedHash, N'Vũ Thùy Linh',      N'guest',       1, DATEADD(DAY, 8, @t0)),
        (N'tuan@example.invalid',   @seedHash, N'Lê Minh Tuấn',      N'family_head', 1, DATEADD(DAY, 9, @t0)),
        (N'ha@example.invalid',     @seedHash, N'Lê Thu Hà',         N'member',      1, DATEADD(DAY, 9, @t0));

    SELECT @uTruong = UserId FROM core.Users WHERE Email = N'truong@example.invalid';
    SELECT @uMai    = UserId FROM core.Users WHERE Email = N'mai@example.invalid';
    SELECT @uHung   = UserId FROM core.Users WHERE Email = N'hung@example.invalid';
    SELECT @uLan    = UserId FROM core.Users WHERE Email = N'lan@example.invalid';
    SELECT @uPhuc   = UserId FROM core.Users WHERE Email = N'phuc@example.invalid';
    SELECT @uHoa    = UserId FROM core.Users WHERE Email = N'hoa@example.invalid';
    SELECT @uMinh   = UserId FROM core.Users WHERE Email = N'minh@example.invalid';
    SELECT @uThao   = UserId FROM core.Users WHERE Email = N'thao@example.invalid';
    SELECT @uNam    = UserId FROM core.Users WHERE Email = N'nam@example.invalid';
    SELECT @uAn     = UserId FROM core.Users WHERE Email = N'an@example.invalid';
    SELECT @uKhanh  = UserId FROM core.Users WHERE Email = N'khanh@example.invalid';
    SELECT @uLinh   = UserId FROM core.Users WHERE Email = N'linh@example.invalid';
    SELECT @uTuan   = UserId FROM core.Users WHERE Email = N'tuan@example.invalid';
    SELECT @uHa     = UserId FROM core.Users WHERE Email = N'ha@example.invalid';

    /* -----------------------------------------------------------------
       5. core.Families (2) và core.Branches (5)
       ----------------------------------------------------------------- */

    INSERT INTO core.Families (Name, CreatedAt)
    VALUES
        (N'Họ Nguyễn Văn — Thạch Thất', @t0),
        (N'Họ Lê Minh — Nam Định',      DATEADD(DAY, 9, @t0));

    SELECT @fam   = Id FROM core.Families WHERE Name = N'Họ Nguyễn Văn — Thạch Thất';
    SELECT @famLe = Id FROM core.Families WHERE Name = N'Họ Lê Minh — Nam Định';

    INSERT INTO core.Branches (FamilyId, Name, CreatedAt)
    VALUES
        (@fam,   N'Chi trưởng',          @t0),
        (@fam,   N'Chi thứ',             @t0),
        (@fam,   N'Chi ba',              @t0),
        (@famLe, N'Chi trưởng Nam Định', DATEADD(DAY, 9, @t0)),
        (@famLe, N'Chi thứ TP.HCM',      DATEADD(DAY, 9, @t0));

    SELECT @brTruong = Id FROM core.Branches WHERE FamilyId = @fam   AND Name = N'Chi trưởng';
    SELECT @brThu    = Id FROM core.Branches WHERE FamilyId = @fam   AND Name = N'Chi thứ';
    SELECT @brBa     = Id FROM core.Branches WHERE FamilyId = @fam   AND Name = N'Chi ba';
    SELECT @brLeND   = Id FROM core.Branches WHERE FamilyId = @famLe AND Name = N'Chi trưởng Nam Định';
    SELECT @brLeHCM  = Id FROM core.Branches WHERE FamilyId = @famLe AND Name = N'Chi thứ TP.HCM';

    /* -----------------------------------------------------------------
       6. genealogy.Members (22 thành viên — 4 thế hệ + 2 gia đình)
       ----------------------------------------------------------------- */

    INSERT INTO genealogy.Members
        (FamilyId, BranchId, UserId, FullName, Gender, BirthDate, Location, CreatedAt)
    VALUES
        /* Họ Nguyễn Văn — Đời 1 */
        (@fam,   @brTruong, NULL,     N'Nguyễn Văn Cẩn',    N'male',   '1938-03-12', N'Thạch Thất, Hà Nội', @t0),
        (@fam,   @brTruong, NULL,     N'Lê Thị Tâm',        N'female', '1942-07-30', N'Thạch Thất, Hà Nội', @t0),

        /* Họ Nguyễn Văn — Đời 2 */
        (@fam,   @brTruong, @uTruong, N'Nguyễn Văn Trường', N'male',   '1968-11-02', N'Hà Nội',             @t0),
        (@fam,   @brTruong, @uMai,    N'Trần Thị Mai',      N'female', '1971-05-18', N'Hà Nội',             @t0),
        (@fam,   @brThu,    @uPhuc,   N'Nguyễn Văn Phúc',   N'male',   '1970-08-15', N'Thạch Thất, Hà Nội', DATEADD(DAY, 1, @t0)),
        (@fam,   @brThu,    @uHoa,    N'Phạm Thị Hoa',      N'female', '1973-12-02', N'Thạch Thất, Hà Nội', DATEADD(DAY, 1, @t0)),
        (@fam,   @brBa,     NULL,     N'Nguyễn Thị Hạnh',   N'female', '1974-04-22', N'Hải Phòng',          DATEADD(DAY, 1, @t0)),
        (@fam,   @brBa,     NULL,     N'Hoàng Văn Đức',     N'male',   '1972-09-10', N'Hải Phòng',          DATEADD(DAY, 1, @t0)),

        /* Họ Nguyễn Văn — Đời 3 */
        (@fam,   @brThu,    @uHung,   N'Nguyễn Văn Hùng',   N'male',   '1995-09-24', N'TP. Hồ Chí Minh',    @t0),
        (@fam,   @brThu,    @uLan,    N'Nguyễn Thị Lan',    N'female', '1999-02-14', N'Đà Nẵng',            @t0),
        (@fam,   @brTruong, NULL,     N'Bùi Minh Châu',     N'female', '1996-11-30', N'TP. Hồ Chí Minh',    DATEADD(DAY, 2, @t0)),
        (@fam,   @brThu,    @uMinh,   N'Nguyễn Văn Minh',   N'male',   '1996-06-19', N'Hà Nội',             DATEADD(DAY, 2, @t0)),
        (@fam,   @brThu,    @uThao,   N'Nguyễn Thị Thảo',   N'female', '1998-12-01', N'Hà Nội',             DATEADD(DAY, 2, @t0)),
        (@fam,   @brThu,    @uNam,    N'Đỗ Hoàng Nam',      N'male',   '1997-03-08', N'Hà Nội',             DATEADD(DAY, 2, @t0)),
        (@fam,   @brBa,     NULL,     N'Nguyễn Quốc Khánh', N'male',   '2000-10-15', N'Hải Phòng',          DATEADD(DAY, 2, @t0)),

        /* Họ Nguyễn Văn — Đời 4 */
        (@fam,   @brTruong, @uAn,     N'Nguyễn Gia An',     N'male',   '2023-05-05', N'TP. Hồ Chí Minh',    DATEADD(DAY, 3, @t0)),
        (@fam,   @brThu,    NULL,     N'Đỗ Minh Khôi',      N'male',   '2024-08-18', N'Hà Nội',             DATEADD(DAY, 3, @t0)),

        /* Họ Lê Minh — Nam Định (3 đời) */
        (@famLe, @brLeND,   NULL,     N'Lê Minh Khai',      N'male',   '1945-01-20', N'Nam Định',           DATEADD(DAY, 9, @t0)),
        (@famLe, @brLeND,   NULL,     N'Ngô Thị Bình',      N'female', '1948-06-11', N'Nam Định',           DATEADD(DAY, 9, @t0)),
        (@famLe, @brLeND,   @uTuan,   N'Lê Minh Tuấn',      N'male',   '1975-09-03', N'Nam Định',           DATEADD(DAY, 9, @t0)),
        (@famLe, @brLeND,   NULL,     N'Đặng Thị Ngọc',     N'female', '1978-11-25', N'Nam Định',           DATEADD(DAY, 9, @t0)),
        (@famLe, @brLeHCM,  @uHa,     N'Lê Thu Hà',         N'female', '2002-04-12', N'TP. Hồ Chí Minh',    DATEADD(DAY, 9, @t0));

    SELECT @mOng    = Id FROM genealogy.Members WHERE FamilyId = @fam   AND FullName = N'Nguyễn Văn Cẩn';
    SELECT @mBa     = Id FROM genealogy.Members WHERE FamilyId = @fam   AND FullName = N'Lê Thị Tâm';
    SELECT @mTruong = Id FROM genealogy.Members WHERE FamilyId = @fam   AND FullName = N'Nguyễn Văn Trường';
    SELECT @mMai    = Id FROM genealogy.Members WHERE FamilyId = @fam   AND FullName = N'Trần Thị Mai';
    SELECT @mPhuc   = Id FROM genealogy.Members WHERE FamilyId = @fam   AND FullName = N'Nguyễn Văn Phúc';
    SELECT @mHoa    = Id FROM genealogy.Members WHERE FamilyId = @fam   AND FullName = N'Phạm Thị Hoa';
    SELECT @mHanh   = Id FROM genealogy.Members WHERE FamilyId = @fam   AND FullName = N'Nguyễn Thị Hạnh';
    SELECT @mDuc    = Id FROM genealogy.Members WHERE FamilyId = @fam   AND FullName = N'Hoàng Văn Đức';
    SELECT @mHung   = Id FROM genealogy.Members WHERE FamilyId = @fam   AND FullName = N'Nguyễn Văn Hùng';
    SELECT @mLan    = Id FROM genealogy.Members WHERE FamilyId = @fam   AND FullName = N'Nguyễn Thị Lan';
    SELECT @mChau   = Id FROM genealogy.Members WHERE FamilyId = @fam   AND FullName = N'Bùi Minh Châu';
    SELECT @mMinh   = Id FROM genealogy.Members WHERE FamilyId = @fam   AND FullName = N'Nguyễn Văn Minh';
    SELECT @mThao   = Id FROM genealogy.Members WHERE FamilyId = @fam   AND FullName = N'Nguyễn Thị Thảo';
    SELECT @mNam    = Id FROM genealogy.Members WHERE FamilyId = @fam   AND FullName = N'Đỗ Hoàng Nam';
    SELECT @mKhanh  = Id FROM genealogy.Members WHERE FamilyId = @fam   AND FullName = N'Nguyễn Quốc Khánh';
    SELECT @mAn     = Id FROM genealogy.Members WHERE FamilyId = @fam   AND FullName = N'Nguyễn Gia An';
    SELECT @mKhoi   = Id FROM genealogy.Members WHERE FamilyId = @fam   AND FullName = N'Đỗ Minh Khôi';
    SELECT @mKhai   = Id FROM genealogy.Members WHERE FamilyId = @famLe AND FullName = N'Lê Minh Khai';
    SELECT @mBinh   = Id FROM genealogy.Members WHERE FamilyId = @famLe AND FullName = N'Ngô Thị Bình';
    SELECT @mTuan   = Id FROM genealogy.Members WHERE FamilyId = @famLe AND FullName = N'Lê Minh Tuấn';
    SELECT @mNgoc   = Id FROM genealogy.Members WHERE FamilyId = @famLe AND FullName = N'Đặng Thị Ngọc';
    SELECT @mHa     = Id FROM genealogy.Members WHERE FamilyId = @famLe AND FullName = N'Lê Thu Hà';

    /* -----------------------------------------------------------------
       7. core.SystemConfigs (6 cấu hình)
       ----------------------------------------------------------------- */

    INSERT INTO core.SystemConfigs (ConfigKey, ConfigValue, Description, UpdatedAt)
    VALUES
        ('demo.directory.enabled',   N'true',                       N'Bật danh bạ demo.',                                    @t0),
        ('demo.family.display_name', N'Họ Nguyễn Văn — Thạch Thất', N'Tên gia đình demo mặc định.',                          @t0),
        ('site.name',                N'FamilyConnect',              N'Tên hiển thị của hệ thống gia phả.',                   @t0),
        ('site.theme',               N'forest',                     N'Tông màu giao diện mặc định (forest/blue/warm).',      @t0),
        ('auth.allow_registration',  N'true',                       N'Cho phép đăng ký tài khoản mới.',                      @t0),
        ('ai.rag.top_k_default',     N'3',                          N'Số đoạn tư liệu mặc định khi tìm kiếm ngữ nghĩa AI.',  @t0);

    /* -----------------------------------------------------------------
       8. genealogy.Educations (14) & WorkHistories (18)
       ----------------------------------------------------------------- */

    INSERT INTO genealogy.Educations
        (MemberId, Institution, Degree, StartDate, EndDate, CreatedAt)
    VALUES
        (@mTruong, N'Đại học Sư phạm Hà Nội',        N'Cử nhân Sư phạm Toán',       '1986-09-01', '1990-06-30', @t0),
        (@mHung,   N'Đại học Bách Khoa TP.HCM',      N'Kỹ sư Công nghệ thông tin',  '2013-09-01', '2018-06-30', @t0),
        (@mLan,    N'Đại học Kinh tế Đà Nẵng',       N'Cử nhân Quản trị kinh doanh','2017-09-01', '2021-06-30', @t0),
        (@mMai,    N'Học viện Tài chính',            N'Cử nhân Kế toán',            '1989-09-01', '1993-06-30', @t0),
        (@mPhuc,   N'Đại học Kiến trúc Hà Nội',      N'Kiến trúc sư Nội thất',      '1988-09-01', '1993-06-30', @t0),
        (@mHoa,    N'Đại học Thương mại Hà Nội',     N'Cử nhân Thương mại',         '1991-09-01', '1995-06-30', @t0),
        (@mHanh,   N'Đại học Hàng hải Việt Nam',     N'Cử nhân Kinh tế biển',       '1992-09-01', '1996-06-30', @t0),
        (@mChau,   N'Đại học Kinh tế TP.HCM',        N'Thạc sĩ Tài chính',          '2014-09-01', '2020-06-30', @t0),
        (@mMinh,   N'Đại học Xây dựng Hà Nội',       N'Kỹ sư Xây dựng dân dụng',    '2014-09-01', '2019-06-30', @t0),
        (@mThao,   N'Đại học Y Hà Nội',              N'Bác sĩ Đa khoa',             '2016-09-01', '2022-06-30', @t0),
        (@mNam,    N'Đại học Bách Khoa Hà Nội',      N'Kỹ sư Khoa học máy tính',    '2015-09-01', '2020-06-30', @t0),
        (@mKhanh,  N'Đại học Giao thông Vận tải',    N'Kỹ sư Logistics',            '2018-09-01', '2023-06-30', @t0),
        (@mTuan,   N'Đại học Nông nghiệp Hà Nội',    N'Kỹ sư Nông học',             '1993-09-01', '1997-06-30', @t0),
        (@mHa,     N'Đại học Ngoại thương CS2',      N'Cử nhân Kinh tế đối ngoại',  '2020-09-01', '2024-06-30', @t0);

    INSERT INTO genealogy.WorkHistories
        (MemberId, Company, Position, StartDate, EndDate, CreatedAt)
    VALUES
        (@mOng,    N'Xưởng mộc truyền thống Thạch Thất', N'Thợ mộc cả / Nghệ nhân',     '1960-01-01', '2005-12-31', @t0),
        (@mTruong, N'Trường THCS Thạch Thất',            N'Giáo viên Toán',             '1990-08-01', '1991-08-31', @t0),
        (@mTruong, N'Trường THPT Thạch Thất',            N'Giáo viên Toán / Tổ trưởng', '1991-09-01', NULL,         @t0),
        (@mMai,    N'Công ty Thương mại Hà Tây',         N'Kế toán tổng hợp',           '1995-03-01', NULL,         @t0),
        (@mHung,   N'Công ty Phần mềm FPT',              N'Kỹ sư phần mềm',             '2018-08-01', '2022-12-31', @t0),
        (@mHung,   N'Tập đoàn Công nghệ VNG',            N'Kỹ sư hệ thống dữ liệu',     '2023-01-15', NULL,         @t0),
        (@mLan,    N'Ngân hàng TMCP Á Châu Đà Nẵng',     N'Chuyên viên khách hàng',     '2021-09-01', NULL,         @t0),
        (@mPhuc,   N'Xưởng mộc mỹ nghệ Phúc An',         N'Giám đốc / Nghệ nhân mộc',   '1995-05-01', NULL,         @t0),
        (@mHoa,    N'Xưởng mộc mỹ nghệ Phúc An',         N'Quản lý tài chính',          '1996-01-01', NULL,         @t0),
        (@mHanh,   N'Cảng Hải Phòng',                    N'Trưởng phòng điều độ',       '1998-04-01', NULL,         @t0),
        (@mDuc,    N'Công ty Vận tải Biển Đông',         N'Kỹ sư máy tàu',              '1996-07-01', NULL,         @t0),
        (@mChau,   N'Công ty Kiểm toán Deloitte VN',     N'Chuyên viên kiểm toán',      '2018-09-01', NULL,         @t0),
        (@mMinh,   N'Tổng công ty Xây dựng Vinaconex',   N'Kỹ sư kết cấu công trình',   '2019-08-01', NULL,         @t0),
        (@mThao,   N'Bệnh viện Nhi Trung ương',          N'Bác sĩ nội trú Nhi khoa',    '2022-09-01', NULL,         @t0),
        (@mNam,    N'Viettel AI Center',                 N'Kỹ sư Trí tuệ nhân tạo',     '2020-08-01', NULL,         @t0),
        (@mKhanh,  N'Công ty Logistics Gemadept',        N'Chuyên viên xuất nhập khẩu', '2023-08-01', NULL,         @t0),
        (@mTuan,   N'Hợp tác xã Nông sản Nam Định',      N'Chủ nhiệm HTX',              '2005-01-01', NULL,         @t0),
        (@mHa,     N'Công ty Xuất nhập khẩu Minh Phú',   N'Chuyên viên kinh doanh',     '2024-08-01', NULL,         @t0);

    /* -----------------------------------------------------------------
       9. core.MemberVerifications (4 yêu cầu)
       ----------------------------------------------------------------- */

    INSERT INTO core.MemberVerifications (UserId, MemberId, Status, CreatedAt)
    VALUES
        (@uHung,  @mHung,  N'approved', DATEADD(DAY, 4, @t0)),
        (@uLan,   @mLan,   N'pending',  DATEADD(DAY, 5, @t0)),
        (@uKhanh, @mKhanh, N'pending',  DATEADD(DAY, 8, @t0)),
        (@uMinh,  @mMinh,  N'approved', DATEADD(DAY, 6, @t0));

    /* -----------------------------------------------------------------
       10. genealogy.ParentChild (24 cạnh) & MemberClosure
       ----------------------------------------------------------------- */

    INSERT INTO genealogy.ParentChild (ParentId, ChildId, CreatedAt)
    VALUES
        /* Đời 1 -> Đời 2 */
        (@mOng,    @mTruong, @t0),
        (@mBa,     @mTruong, @t0),
        (@mOng,    @mPhuc,   @t0),
        (@mBa,     @mPhuc,   @t0),
        (@mOng,    @mHanh,   @t0),
        (@mBa,     @mHanh,   @t0),

        /* Đời 2 -> Đời 3 */
        (@mTruong, @mHung,   @t0),
        (@mMai,    @mHung,   @t0),
        (@mTruong, @mLan,    @t0),
        (@mMai,    @mLan,    @t0),
        (@mPhuc,   @mMinh,   @t0),
        (@mHoa,    @mMinh,   @t0),
        (@mPhuc,   @mThao,   @t0),
        (@mHoa,    @mThao,   @t0),
        (@mHanh,   @mKhanh,  @t0),
        (@mDuc,    @mKhanh,  @t0),

        /* Đời 3 -> Đời 4 */
        (@mHung,   @mAn,     @t0),
        (@mChau,   @mAn,     @t0),
        (@mThao,   @mKhoi,   @t0),
        (@mNam,    @mKhoi,   @t0),

        /* Họ Lê Minh */
        (@mKhai,   @mTuan,   DATEADD(DAY, 9, @t0)),
        (@mBinh,   @mTuan,   DATEADD(DAY, 9, @t0)),
        (@mTuan,   @mHa,     DATEADD(DAY, 9, @t0)),
        (@mNgoc,   @mHa,     DATEADD(DAY, 9, @t0));

    IF OBJECT_ID(N'genealogy.MemberClosure', N'U') IS NOT NULL
    BEGIN
        ;WITH SeedTree AS
        (
            SELECT m.[Id] AS AncestorId, m.[Id] AS DescendantId, 0 AS Depth
            FROM [genealogy].[Members] m
            WHERE m.[FamilyId] IN (@fam, @famLe)
            UNION ALL
            SELECT t.AncestorId, pc.[ChildId], t.Depth + 1
            FROM SeedTree t
            INNER JOIN [genealogy].[ParentChild] pc ON pc.[ParentId] = t.DescendantId
        ),
        Aggregated AS
        (
            SELECT AncestorId, DescendantId, MIN(Depth) AS Depth
            FROM SeedTree
            GROUP BY AncestorId, DescendantId
        )
        INSERT INTO [genealogy].[MemberClosure] ([AncestorId], [DescendantId], [Depth])
        SELECT a.AncestorId, a.DescendantId, a.Depth
        FROM Aggregated a
        WHERE NOT EXISTS (
            SELECT 1
            FROM [genealogy].[MemberClosure] mc
            WHERE mc.[AncestorId]   = a.AncestorId
              AND mc.[DescendantId] = a.DescendantId
        );
    END;

    /* -----------------------------------------------------------------
       11. genealogy.Marriages (8 cặp vợ chồng)
       ----------------------------------------------------------------- */

    INSERT INTO genealogy.Marriages (Spouse1Id, Spouse2Id, MarriedDate, CreatedAt)
    VALUES
        (CASE WHEN CONVERT(CHAR(36), @mOng)    < CONVERT(CHAR(36), @mBa)   THEN @mOng    ELSE @mBa   END,
         CASE WHEN CONVERT(CHAR(36), @mOng)    < CONVERT(CHAR(36), @mBa)   THEN @mBa     ELSE @mOng  END,
         '1965-12-20', @t0),
        (CASE WHEN CONVERT(CHAR(36), @mTruong) < CONVERT(CHAR(36), @mMai)  THEN @mTruong ELSE @mMai  END,
         CASE WHEN CONVERT(CHAR(36), @mTruong) < CONVERT(CHAR(36), @mMai)  THEN @mMai    ELSE @mTruong END,
         '1994-04-10', @t0),
        (CASE WHEN CONVERT(CHAR(36), @mPhuc)   < CONVERT(CHAR(36), @mHoa)  THEN @mPhuc   ELSE @mHoa  END,
         CASE WHEN CONVERT(CHAR(36), @mPhuc)   < CONVERT(CHAR(36), @mHoa)  THEN @mHoa    ELSE @mPhuc END,
         '1995-02-18', @t0),
        (CASE WHEN CONVERT(CHAR(36), @mHanh)   < CONVERT(CHAR(36), @mDuc)  THEN @mHanh   ELSE @mDuc  END,
         CASE WHEN CONVERT(CHAR(36), @mHanh)   < CONVERT(CHAR(36), @mDuc)  THEN @mDuc    ELSE @mHanh END,
         '1999-11-12', @t0),
        (CASE WHEN CONVERT(CHAR(36), @mHung)   < CONVERT(CHAR(36), @mChau) THEN @mHung   ELSE @mChau END,
         CASE WHEN CONVERT(CHAR(36), @mHung)   < CONVERT(CHAR(36), @mChau) THEN @mChau   ELSE @mHung END,
         '2021-10-10', @t0),
        (CASE WHEN CONVERT(CHAR(36), @mThao)   < CONVERT(CHAR(36), @mNam)  THEN @mThao   ELSE @mNam  END,
         CASE WHEN CONVERT(CHAR(36), @mThao)   < CONVERT(CHAR(36), @mNam)  THEN @mNam    ELSE @mThao END,
         '2023-03-15', @t0),
        (CASE WHEN CONVERT(CHAR(36), @mKhai)   < CONVERT(CHAR(36), @mBinh) THEN @mKhai   ELSE @mBinh END,
         CASE WHEN CONVERT(CHAR(36), @mKhai)   < CONVERT(CHAR(36), @mBinh) THEN @mBinh   ELSE @mKhai END,
         '1972-02-08', DATEADD(DAY, 9, @t0)),
        (CASE WHEN CONVERT(CHAR(36), @mTuan)   < CONVERT(CHAR(36), @mNgoc) THEN @mTuan   ELSE @mNgoc END,
         CASE WHEN CONVERT(CHAR(36), @mTuan)   < CONVERT(CHAR(36), @mNgoc) THEN @mNgoc   ELSE @mTuan END,
         '2000-12-05', DATEADD(DAY, 9, @t0));

    /* -----------------------------------------------------------------
       12. community.Posts (15), PostMedia (12), Comments (24),
           Reactions (32), ReportedContents (3)
       ----------------------------------------------------------------- */

    INSERT INTO community.Posts (UserId, FamilyId, Content, IsAnnouncement, CreatedAt)
    VALUES
        (@uTruong, @fam,   N'Nhà mình đã scan xong cuốn gia phả cũ viết tay từ năm 1998, mọi người vào mục Di sản xem và góp ý thêm thông tin các chi nhánh nhé.', 1, DATEADD(DAY, 10, @t0)),
        (@uHung,   @fam,   N'Ảnh chụp buổi giỗ tổ năm ngoái con đã tải lên thư viện ảnh của sự kiện. Cả ba chi trưởng, thứ, ba năm ngoái đều về đông đủ.', 0, DATEADD(DAY, 12, @t0)),
        (@uPhuc,   @fam,   N'THÔNG BÁO KẾ HOẠCH TU SỬA SÂN NHÀ THỜ HỌ: Ban đại diện dòng họ dự kiến lát lại gạch bát tràng sân trước và sơn thếp lại hoành phi câu đối trước dịp lễ cuối năm. Kính mời đại diện các chi cho ý kiến.', 1, DATEADD(DAY, 25, @t0)),
        (@uMai,    @fam,   N'Chiều nay cả nhà nấu chè kho và gói bánh chưng chuẩn bị lễ giỗ. Các cháu ở xa nhớ gửi ảnh chúc sức khỏe ông bà nhé!', 0, DATEADD(DAY, 32, @t0)),
        (@uMinh,   @fam,   N'Em vừa khảo sát lại kết cấu mái gỗ lim nhà thờ họ Thạch Thất. Phần vì kèo do cụ Cẩn dựng năm 1975-1977 vẫn còn rất chắc chắn, chỉ cần thay một số ngói mũi hài bị rạn.', 0, DATEADD(DAY, 45, @t0)),
        (@uThao,   @fam,   N'Chia sẻ nhỏ cho các bác và cô chú: Thời tiết chuyển mùa lạnh, người lớn tuổi trong họ nhớ giữ ấm buổi sáng và đo huyết áp đều đặn. Nếu cần tư vấn đơn thuốc cứ nhắn cho cháu Thảo nhé.', 0, DATEADD(DAY, 60, @t0)),
        (@uTruong, @fam,   N'THÔNG BÁO QUỸ KHUYẾN HỌC DÒNG HỌ NĂM 2026: Năm nay quỹ khuyến học họ Nguyễn Văn dành 15 suất học bổng cho các cháu đạt danh hiệu học sinh giỏi và đỗ đại học. Hạn nộp danh sách đến hết tháng 12/2026.', 1, DATEADD(DAY, 90, @t0)),
        (@uPhuc,   @fam,   N'Xưởng mộc Phúc An vừa hoàn thiện bộ bàn thờ gỗ gụ chạm tứ linh theo mẫu cổ của cụ Cẩn truyền lại. Mời các anh chị em cuối tuần rảnh ghé xưởng thưởng trà xem tác phẩm.', 0, DATEADD(DAY, 115, @t0)),
        (@uHung,   @fam,   N'Bé Gia An hôm nay tròn 3 tuổi, rất thích xem ảnh ông cố Cẩn và nghe kể chuyện làng nghề mộc Thạch Thất. Con đăng vài tấm kỷ niệm của hai bố con ở TP.HCM.', 0, DATEADD(DAY, 140, @t0)),
        (@uNam,    @fam,   N'Cuối tuần vừa rồi vợ chồng con đưa bé Khôi về thăm nhà thờ họ và gặp gỡ bác Trường, chú Phúc. Không khí làng quê thanh bình quá!', 0, DATEADD(DAY, 180, @t0)),
        (@uHoa,    @fam,   N'Danh sách đóng góp quỹ tu sửa nhà thờ họ đợt 1 đã được tổng hợp đầy đủ, công khai minh bạch. Cô cảm ơn tấm lòng của toàn thể con cháu các chi.', 0, DATEADD(DAY, 220, @t0)),
        (@uMinh,   @fam,   N'Chia sẻ bản vẽ 3D phối cảnh khu vườn và cổng tam quan mới cho nhà thờ họ Nguyễn Văn — Thạch Thất. Mọi người xem bố cục cây xanh thế này đã hài hòa chưa ạ?', 0, DATEADD(DAY, 280, @t0)),
        (@uTruong, @fam,   N'Nhắc lịch họp mặt cuối năm và lễ tổng kết quỹ khuyến học vào tháng 12/2026. Mọi người vào mục Lịch gia đình xác nhận tham dự (RSVP) để ban tổ chức chuẩn bị cỗ nhé.', 1, DATEADD(DAY, 320, @t0)),
        (@uTuan,   @famLe, N'Chào mừng con cháu họ Lê Minh — Nam Định cùng tham gia không gian FamilyConnect để kết nối hai chi Bắc - Nam.', 1, DATEADD(DAY, 30, @t0)),
        (@uHa,     @famLe, N'Con vừa đặt vé máy bay từ TP.HCM về Nam Định ăn Tết sớm với ông bà nội và bố mẹ. Hẹn gặp cả nhà mình nhé!', 0, DATEADD(DAY, 310, @t0));

    SELECT @p1  = Id FROM community.Posts WHERE FamilyId = @fam   AND CreatedAt = DATEADD(DAY, 10,  @t0);
    SELECT @p2  = Id FROM community.Posts WHERE FamilyId = @fam   AND CreatedAt = DATEADD(DAY, 12,  @t0);
    SELECT @p3  = Id FROM community.Posts WHERE FamilyId = @fam   AND CreatedAt = DATEADD(DAY, 25,  @t0);
    SELECT @p4  = Id FROM community.Posts WHERE FamilyId = @fam   AND CreatedAt = DATEADD(DAY, 32,  @t0);
    SELECT @p5  = Id FROM community.Posts WHERE FamilyId = @fam   AND CreatedAt = DATEADD(DAY, 45,  @t0);
    SELECT @p6  = Id FROM community.Posts WHERE FamilyId = @fam   AND CreatedAt = DATEADD(DAY, 60,  @t0);
    SELECT @p7  = Id FROM community.Posts WHERE FamilyId = @fam   AND CreatedAt = DATEADD(DAY, 90,  @t0);
    SELECT @p8  = Id FROM community.Posts WHERE FamilyId = @fam   AND CreatedAt = DATEADD(DAY, 115, @t0);
    SELECT @p9  = Id FROM community.Posts WHERE FamilyId = @fam   AND CreatedAt = DATEADD(DAY, 140, @t0);
    SELECT @p10 = Id FROM community.Posts WHERE FamilyId = @fam   AND CreatedAt = DATEADD(DAY, 180, @t0);
    SELECT @p11 = Id FROM community.Posts WHERE FamilyId = @fam   AND CreatedAt = DATEADD(DAY, 220, @t0);
    SELECT @p12 = Id FROM community.Posts WHERE FamilyId = @fam   AND CreatedAt = DATEADD(DAY, 280, @t0);
    SELECT @p13 = Id FROM community.Posts WHERE FamilyId = @fam   AND CreatedAt = DATEADD(DAY, 320, @t0);
    SELECT @p14 = Id FROM community.Posts WHERE FamilyId = @famLe AND CreatedAt = DATEADD(DAY, 30,  @t0);
    SELECT @p15 = Id FROM community.Posts WHERE FamilyId = @famLe AND CreatedAt = DATEADD(DAY, 310, @t0);

    INSERT INTO community.PostMedia (PostId, MediaUrl, MediaType, CreatedAt)
    VALUES
        (@p1,  N'/media/posts/fc-giapha-scan.jpg',          N'image', DATEADD(DAY, 10,  @t0)),
        (@p2,  N'/media/posts/fc-gioto-2025.jpg',           N'image', DATEADD(DAY, 12,  @t0)),
        (@p2,  N'/media/posts/fc-gioto-san-nha-tho.jpg',    N'image', DATEADD(DAY, 12,  @t0)),
        (@p3,  N'/media/posts/fc-nha-tho-tu-sua.jpg',       N'image', DATEADD(DAY, 25,  @t0)),
        (@p4,  N'/media/posts/fc-banh-chung-tet.jpg',       N'image', DATEADD(DAY, 32,  @t0)),
        (@p5,  N'/media/posts/fc-mai-go-lim.jpg',           N'image', DATEADD(DAY, 45,  @t0)),
        (@p8,  N'/media/posts/fc-xuong-moc-thach-that.jpg', N'image', DATEADD(DAY, 115, @t0)),
        (@p8,  N'/media/posts/fc-cham-khac-go.jpg',         N'image', DATEADD(DAY, 115, @t0)),
        (@p9,  N'/media/posts/fc-gia-an-hcm.jpg',           N'image', DATEADD(DAY, 140, @t0)),
        (@p10, N'/media/posts/fc-ve-que-thach-that.jpg',    N'image', DATEADD(DAY, 180, @t0)),
        (@p12, N'/media/posts/fc-cong-tam-quan-3d.jpg',     N'image', DATEADD(DAY, 280, @t0)),
        (@p14, N'/media/posts/fc-ho-le-nam-dinh.jpg',       N'image', DATEADD(DAY, 30,  @t0));

    INSERT INTO community.Comments (PostId, UserId, Content, CreatedAt)
    VALUES
        (@p1,  @uMai,    N'Cảm ơn anh, chữ trong bản scan đọc rõ lắm.', DATEADD(DAY, 10,  @t0)),
        (@p1,  @uHung,   N'Con sẽ gõ lại phần chữ Nôm sang chữ quốc ngữ để Trợ lý AI học luôn ạ.', DATEADD(DAY, 11,  @t0)),
        (@p2,  @uTruong, N'Ảnh đẹp lắm, nhớ ghi chú tên từng bác trong ảnh để con cháu đời sau biết.', DATEADD(DAY, 12,  @t0)),
        (@p2,  @uPhuc,   N'Năm tới chi thứ sẽ bố trí thêm phông bạt cho rộng rãi.', DATEADD(DAY, 13,  @t0)),
        (@p3,  @uTruong, N'Nhất trí cao với phương án lát gạch bát tràng, giữ đúng nét cổ kính.', DATEADD(DAY, 26,  @t0)),
        (@p3,  @uMinh,   N'Cháu xin nhận phần lên dự toán vật tư và giám sát thi công miễn phí ạ.', DATEADD(DAY, 26,  @t0)),
        (@p3,  @uHung,   N'Vợ chồng con ở TP.HCM xin gửi ủng hộ quỹ tu sửa qua tài khoản cô Hoa nhé.', DATEADD(DAY, 27,  @t0)),
        (@p4,  @uThao,   N'Nhìn nồi bánh chưng nhớ quê quá bác Mai ơi!', DATEADD(DAY, 32,  @t0)),
        (@p4,  @uHoa,    N'Sáng mai em sang phụ chị gói bánh nhé.', DATEADD(DAY, 32,  @t0)),
        (@p5,  @uPhuc,   N'Gỗ lim xưa cụ Cẩn chọn kỹ lắm, gần 50 năm mà chưa hề mối mọt.', DATEADD(DAY, 46,  @t0)),
        (@p6,  @uTruong, N'Cảm ơn bác sĩ Thảo, cả nhà có bác sĩ trẻ thật yên tâm.', DATEADD(DAY, 61,  @t0)),
        (@p6,  @uMai,    N'Cảm ơn cháu nhiều, bác sẽ nhắc ông uống thuốc đúng giờ.', DATEADD(DAY, 61,  @t0)),
        (@p7,  @uPhuc,   N'Chi thứ năm nay có 4 cháu đạt học sinh giỏi, chú sẽ gửi danh sách sớm.', DATEADD(DAY, 91,  @t0)),
        (@p7,  @uNam,    N'Ý nghĩa quá ạ, vợ chồng con xin góp thêm vào quỹ khuyến học năm nay.', DATEADD(DAY, 92,  @t0)),
        (@p8,  @uTruong, N'Đường nét chạm khắc tinh xảo đúng chất Thạch Thất!', DATEADD(DAY, 116, @t0)),
        (@p8,  @uMinh,   N'Bố làm bộ này mất hơn hai tháng, kỳ công lắm ạ.', DATEADD(DAY, 116, @t0)),
        (@p9,  @uMai,    N'Chúc cháu nội Gia An hay ăn chóng lớn, Tết nhớ về với ông bà nhé!', DATEADD(DAY, 141, @t0)),
        (@p9,  @uThao,   N'Em An càng lớn càng giống anh Hùng quá!', DATEADD(DAY, 141, @t0)),
        (@p10, @uHoa,    N'Lần sau hai đứa về ở chơi lâu hơn nha.', DATEADD(DAY, 181, @t0)),
        (@p11, @uHung,   N'Cảm ơn cô Hoa đã ghi chép rất rõ ràng và chu đáo ạ.', DATEADD(DAY, 221, @t0)),
        (@p12, @uTruong, N'Phối cảnh rất đẹp, nên trồng thêm cây đại hoặc cây hoa sữa góc sân.', DATEADD(DAY, 281, @t0)),
        (@p13, @uPhuc,   N'Nhà chú đã bấm xác nhận tham dự đầy đủ trên Lịch gia đình rồi nhé.', DATEADD(DAY, 321, @t0)),
        (@p13, @uMinh,   N'Em Minh xác nhận tham dự ạ!', DATEADD(DAY, 321, @t0)),
        (@p14, @uHa,     N'Tuyệt vời quá bố ơi, con đã cập nhật đầy đủ hồ sơ của con rồi ạ.', DATEADD(DAY, 31,  @t0));

    SELECT @c19 = Id FROM community.Comments WHERE PostId = @p10 AND UserId = @uHoa;

    INSERT INTO community.Reactions (PostId, UserId, Type, CreatedAt)
    VALUES
        (@p1,  @uMai,    N'Like', DATEADD(DAY, 10,  @t0)),
        (@p1,  @uHung,   N'Love', DATEADD(DAY, 11,  @t0)),
        (@p2,  @uTruong, N'Like', DATEADD(DAY, 12,  @t0)),
        (@p1,  @uPhuc,   N'Love', DATEADD(DAY, 11,  @t0)),
        (@p1,  @uMinh,   N'Wow',  DATEADD(DAY, 11,  @t0)),
        (@p1,  @uThao,   N'Like', DATEADD(DAY, 12,  @t0)),
        (@p2,  @uMai,    N'Love', DATEADD(DAY, 12,  @t0)),
        (@p2,  @uPhuc,   N'Like', DATEADD(DAY, 13,  @t0)),
        (@p2,  @uHoa,    N'Love', DATEADD(DAY, 13,  @t0)),
        (@p3,  @uTruong, N'Like', DATEADD(DAY, 25,  @t0)),
        (@p3,  @uMinh,   N'Like', DATEADD(DAY, 26,  @t0)),
        (@p3,  @uHung,   N'Love', DATEADD(DAY, 27,  @t0)),
        (@p4,  @uThao,   N'Love', DATEADD(DAY, 32,  @t0)),
        (@p4,  @uHoa,    N'Haha', DATEADD(DAY, 32,  @t0)),
        (@p5,  @uTruong, N'Wow',  DATEADD(DAY, 45,  @t0)),
        (@p5,  @uPhuc,   N'Like', DATEADD(DAY, 46,  @t0)),
        (@p6,  @uTruong, N'Love', DATEADD(DAY, 60,  @t0)),
        (@p6,  @uMai,    N'Love', DATEADD(DAY, 61,  @t0)),
        (@p7,  @uPhuc,   N'Love', DATEADD(DAY, 90,  @t0)),
        (@p7,  @uNam,    N'Like', DATEADD(DAY, 91,  @t0)),
        (@p7,  @uHung,   N'Love', DATEADD(DAY, 92,  @t0)),
        (@p8,  @uTruong, N'Wow',  DATEADD(DAY, 115, @t0)),
        (@p8,  @uMinh,   N'Love', DATEADD(DAY, 116, @t0)),
        (@p9,  @uMai,    N'Love', DATEADD(DAY, 140, @t0)),
        (@p9,  @uThao,   N'Love', DATEADD(DAY, 141, @t0)),
        (@p9,  @uHoa,    N'Haha', DATEADD(DAY, 141, @t0)),
        (@p10, @uPhuc,   N'Like', DATEADD(DAY, 180, @t0)),
        (@p12, @uTruong, N'Wow',  DATEADD(DAY, 280, @t0)),
        (@p13, @uPhuc,   N'Like', DATEADD(DAY, 320, @t0)),
        (@p13, @uMinh,   N'Like', DATEADD(DAY, 321, @t0)),
        (@p14, @uHa,     N'Love', DATEADD(DAY, 30,  @t0)),
        (@p15, @uTuan,   N'Love', DATEADD(DAY, 310, @t0));

    INSERT INTO community.ReportedContents (TargetId, TargetType, ReportedBy, Reason, Status, CreatedAt)
    VALUES
        (@p10, N'post',    @uMinh, N'Kiểm tra lại quyền riêng tư hình ảnh trẻ nhỏ trước khi công khai rộng rãi.', N'pending',   DATEADD(DAY, 185, @t0)),
        (@c19, N'comment', @uHung, N'Bình luận trùng lặp cần rà soát.',                                           N'pending',   DATEADD(DAY, 186, @t0)),
        (@p4,  N'post',    @uNam,  N'Báo cáo nhầm thao tác.',                                                     N'dismissed', DATEADD(DAY, 35,  @t0));

    /* -----------------------------------------------------------------
       13. community.Events (10), EventReminders (6), EventGalleries (10),
           EventParticipants (28), Notifications (8)
       ----------------------------------------------------------------- */

    INSERT INTO community.Events (FamilyId, Title, EventDate, Location, CreatedAt)
    VALUES
        (@fam,   N'Giỗ tổ họ Nguyễn Văn',                    CAST('2026-03-15T07:30:00' AS DATETIME2(3)), N'Nhà thờ họ, Thạch Thất, Hà Nội',  @t0),
        (@fam,   N'Họp mặt đầu xuân Bính Ngọ',               CAST('2026-02-20T18:00:00' AS DATETIME2(3)), N'Nhà ông Trường, Hà Nội',          @t0),
        (@fam,   N'Lễ mừng thọ cụ Lê Thị Tâm 84 tuổi',       CAST('2026-07-30T09:00:00' AS DATETIME2(3)), N'Nhà thờ họ, Thạch Thất, Hà Nội',  DATEADD(DAY, 60,  @t0)),
        (@fam,   N'Lễ trao học bổng Quỹ khuyến học đợt 1',   CAST('2026-08-22T08:30:00' AS DATETIME2(3)), N'Nhà văn hóa thôn, Thạch Thất',    DATEADD(DAY, 90,  @t0)),
        (@fam,   N'Họp ban đại diện tu sửa nhà thờ họ',      CAST('2026-11-30T09:00:00' AS DATETIME2(3)), N'Nhà thờ họ, Thạch Thất, Hà Nội',  DATEADD(DAY, 290, @t0)),
        (@fam,   N'Lễ tạ mộ & Tổng kết cuối năm 2026',       CAST('2026-12-20T08:00:00' AS DATETIME2(3)), N'Nhà thờ họ, Thạch Thất, Hà Nội',  DATEADD(DAY, 300, @t0)),
        (@fam,   N'Họp mặt chi nhánh phía Nam',              CAST('2026-12-27T11:00:00' AS DATETIME2(3)), N'Quận Bình Thạnh, TP. Hồ Chí Minh',DATEADD(DAY, 310, @t0)),
        (@fam,   N'Giỗ tổ họ Nguyễn Văn năm 2027',           CAST('2027-03-25T07:30:00' AS DATETIME2(3)), N'Nhà thờ họ, Thạch Thất, Hà Nội',  DATEADD(DAY, 320, @t0)),
        (@famLe, N'Lễ giỗ tổ họ Lê Minh — Nam Định',         CAST('2026-12-12T08:00:00' AS DATETIME2(3)), N'Từ đường họ Lê, Nam Định',        DATEADD(DAY, 100, @t0)),
        (@famLe, N'Tất niên gia đình họ Lê Minh',            CAST('2027-01-24T17:30:00' AS DATETIME2(3)), N'TP. Nam Định',                    DATEADD(DAY, 300, @t0));

    SELECT @e1  = Id FROM community.Events WHERE FamilyId = @fam   AND Title = N'Giỗ tổ họ Nguyễn Văn';
    SELECT @e2  = Id FROM community.Events WHERE FamilyId = @fam   AND Title = N'Họp mặt đầu xuân Bính Ngọ';
    SELECT @e3  = Id FROM community.Events WHERE FamilyId = @fam   AND Title = N'Lễ mừng thọ cụ Lê Thị Tâm 84 tuổi';
    SELECT @e4  = Id FROM community.Events WHERE FamilyId = @fam   AND Title = N'Lễ trao học bổng Quỹ khuyến học đợt 1';
    SELECT @e5  = Id FROM community.Events WHERE FamilyId = @fam   AND Title = N'Họp ban đại diện tu sửa nhà thờ họ';
    SELECT @e6  = Id FROM community.Events WHERE FamilyId = @fam   AND Title = N'Lễ tạ mộ & Tổng kết cuối năm 2026';
    SELECT @e7  = Id FROM community.Events WHERE FamilyId = @fam   AND Title = N'Họp mặt chi nhánh phía Nam';
    SELECT @e8  = Id FROM community.Events WHERE FamilyId = @fam   AND Title = N'Giỗ tổ họ Nguyễn Văn năm 2027';
    SELECT @e9  = Id FROM community.Events WHERE FamilyId = @famLe AND Title = N'Lễ giỗ tổ họ Lê Minh — Nam Định';
    SELECT @e10 = Id FROM community.Events WHERE FamilyId = @famLe AND Title = N'Tất niên gia đình họ Lê Minh';

    INSERT INTO community.EventReminders (EventId, ReminderTime, Status, UserId, CreatedAt)
    VALUES
        (@e1, '2026-03-14T07:30:00', N'sent',    NULL,   DATEADD(DAY, 14,  @t0)),
        (@e3, '2026-07-29T09:00:00', N'sent',    NULL,   DATEADD(DAY, 65,  @t0)),
        (@e5, '2026-11-29T08:00:00', N'sent',    NULL,   DATEADD(DAY, 295, @t0)),
        (@e6, '2026-12-19T08:00:00', N'pending', NULL,   DATEADD(DAY, 305, @t0)),
        (@e7, '2026-12-26T10:00:00', N'pending', @uHung, DATEADD(DAY, 312, @t0)),
        (@e9, '2026-12-11T08:00:00', N'pending', NULL,   DATEADD(DAY, 105, @t0));

    SELECT @rem1 = Id FROM community.EventReminders WHERE EventId = @e1;
    SELECT @rem2 = Id FROM community.EventReminders WHERE EventId = @e3;
    SELECT @rem3 = Id FROM community.EventReminders WHERE EventId = @e5;
    SELECT @rem6 = Id FROM community.EventReminders WHERE EventId = @e9;

    INSERT INTO community.EventGalleries (EventId, MediaUrl, UploadedBy, CreatedAt)
    VALUES
        (@e1, N'/media/events/fc-event-gioto-1.jpg',   @uHung,   DATEADD(DAY, 15,  @t0)),
        (@e1, N'/media/events/fc-event-gioto-2.jpg',   @uTruong, DATEADD(DAY, 15,  @t0)),
        (@e1, N'/media/events/fc-event-gioto-3.jpg',   @uPhuc,   DATEADD(DAY, 16,  @t0)),
        (@e2, N'/media/events/fc-event-dauxuan-1.jpg', @uMai,    DATEADD(DAY, 47,  @t0)),
        (@e2, N'/media/events/fc-event-dauxuan-2.jpg', @uMinh,   DATEADD(DAY, 47,  @t0)),
        (@e3, N'/media/events/fc-event-mungtho-1.jpg', @uThao,   DATEADD(DAY, 207, @t0)),
        (@e3, N'/media/events/fc-event-mungtho-2.jpg', @uNam,    DATEADD(DAY, 207, @t0)),
        (@e4, N'/media/events/fc-event-hocbong-1.jpg', @uTruong, DATEADD(DAY, 230, @t0)),
        (@e5, N'/media/events/fc-event-tusua-1.jpg',   @uMinh,   DATEADD(DAY, 295, @t0)),
        (@e9, N'/media/events/fc-event-leminh-1.jpg',  @uTuan,   DATEADD(DAY, 110, @t0));

    INSERT INTO community.EventParticipants (EventId, MemberId, RsvpStatus, CreatedAt)
    VALUES
        (@e1, @mTruong, N'Going',    DATEADD(DAY, 15,  @t0)),
        (@e1, @mMai,    N'Going',    DATEADD(DAY, 15,  @t0)),
        (@e1, @mHung,   N'Maybe',    DATEADD(DAY, 16,  @t0)),
        (@e1, @mLan,    N'Declined', DATEADD(DAY, 16,  @t0)),
        (@e1, @mPhuc,   N'Going',    DATEADD(DAY, 16,  @t0)),
        (@e1, @mHoa,    N'Going',    DATEADD(DAY, 16,  @t0)),
        (@e1, @mMinh,   N'Going',    DATEADD(DAY, 16,  @t0)),
        (@e1, @mThao,   N'Going',    DATEADD(DAY, 17,  @t0)),
        (@e2, @mTruong, N'Going',    DATEADD(DAY, 17,  @t0)),
        (@e2, @mHung,   N'Going',    DATEADD(DAY, 17,  @t0)),
        (@e2, @mPhuc,   N'Going',    DATEADD(DAY, 17,  @t0)),
        (@e2, @mMinh,   N'Going',    DATEADD(DAY, 18,  @t0)),
        (@e5, @mTruong, N'Going',    DATEADD(DAY, 291, @t0)),
        (@e5, @mPhuc,   N'Going',    DATEADD(DAY, 291, @t0)),
        (@e5, @mMinh,   N'Going',    DATEADD(DAY, 292, @t0)),
        (@e5, @mHanh,   N'Maybe',    DATEADD(DAY, 292, @t0)),
        (@e6, @mTruong, N'Going',    DATEADD(DAY, 301, @t0)),
        (@e6, @mMai,    N'Going',    DATEADD(DAY, 301, @t0)),
        (@e6, @mPhuc,   N'Going',    DATEADD(DAY, 302, @t0)),
        (@e6, @mHoa,    N'Going',    DATEADD(DAY, 302, @t0)),
        (@e6, @mMinh,   N'Going',    DATEADD(DAY, 303, @t0)),
        (@e6, @mThao,   N'Maybe',    DATEADD(DAY, 303, @t0)),
        (@e6, @mHung,   N'Pending',  DATEADD(DAY, 304, @t0)),
        (@e7, @mHung,   N'Going',    DATEADD(DAY, 311, @t0)),
        (@e7, @mChau,   N'Going',    DATEADD(DAY, 311, @t0)),
        (@e7, @mAn,     N'Going',    DATEADD(DAY, 311, @t0)),
        (@e9, @mTuan,   N'Going',    DATEADD(DAY, 105, @t0)),
        (@e9, @mHa,     N'Going',    DATEADD(DAY, 106, @t0));

    IF OBJECT_ID(N'community.Notifications', N'U') IS NOT NULL
    BEGIN
        INSERT INTO community.Notifications (UserId, FamilyId, EventId, ReminderId, Title, Body, CreatedAt, ReadAt)
        VALUES
            (@uTruong, @fam,   @e5, @rem3, N'Nhắc lịch: Họp ban đại diện tu sửa nhà thờ họ',      N'Sự kiện diễn ra lúc 09:00 ngày 30/11/2026 tại Nhà thờ họ, Thạch Thất, Hà Nội.', DATEADD(DAY, 325, @t0), NULL),
            (@uTruong, @fam,   @e1, @rem1, N'Nhắc lịch: Giỗ tổ họ Nguyễn Văn',                    N'Nhắc trước 1 ngày: Giỗ tổ tại Nhà thờ họ, Thạch Thất, Hà Nội.',                 DATEADD(DAY, 68,  @t0), DATEADD(DAY, 69, @t0)),
            (@uTruong, @fam,   @e3, @rem2, N'Nhắc lịch: Lễ mừng thọ cụ Lê Thị Tâm 84 tuổi',       N'Kính mời các chi tề tựu đông đủ tại Nhà thờ họ lúc 09:00.',                      DATEADD(DAY, 205, @t0), NULL),
            (@uPhuc,   @fam,   @e5, @rem3, N'Nhắc lịch: Họp ban đại diện tu sửa nhà thờ họ',      N'Sự kiện diễn ra lúc 09:00 ngày 30/11/2026 tại Nhà thờ họ, Thạch Thất, Hà Nội.', DATEADD(DAY, 325, @t0), NULL),
            (@uMai,    @fam,   @e5, @rem3, N'Nhắc lịch: Họp ban đại diện tu sửa nhà thờ họ',      N'Sự kiện diễn ra lúc 09:00 ngày 30/11/2026 tại Nhà thờ họ, Thạch Thất, Hà Nội.', DATEADD(DAY, 325, @t0), NULL),
            (@uHung,   @fam,   @e5, @rem3, N'Nhắc lịch: Họp ban đại diện tu sửa nhà thờ họ',      N'Sự kiện diễn ra lúc 09:00 ngày 30/11/2026 tại Nhà thờ họ, Thạch Thất, Hà Nội.', DATEADD(DAY, 325, @t0), NULL),
            (@uMinh,   @fam,   @e5, @rem3, N'Nhắc lịch: Họp ban đại diện tu sửa nhà thờ họ',      N'Sự kiện diễn ra lúc 09:00 ngày 30/11/2026 tại Nhà thờ họ, Thạch Thất, Hà Nội.', DATEADD(DAY, 325, @t0), NULL),
            (@uTuan,   @famLe, @e9, @rem6, N'Nhắc lịch: Lễ giỗ tổ họ Lê Minh — Nam Định',         N'Sự kiện diễn ra lúc 08:00 ngày 12/12/2026 tại Từ đường họ Lê, Nam Định.',       DATEADD(DAY, 325, @t0), NULL);
    END;

    /* -----------------------------------------------------------------
       14. heritage.Items (16 tư liệu — Id tự cấp bằng NEWID())
       ----------------------------------------------------------------- */

    INSERT INTO heritage.Items
        (FamilyId, CreatedByUserId, Type, Title, Description, Content, MediaUrl, CreatedAt)
    VALUES
        (@fam, @uTruong, N'document',
         N'Gia phả họ Nguyễn Văn bản scan 1998',
         N'Bản scan cuốn gia phả viết tay, 42 trang.',
         N'Cuốn gia phả do cụ Nguyễn Văn Cẩn chép tay năm 1998, ghi lại bảy đời kể từ cụ tổ Nguyễn Văn Đạt tại xã Chàng Sơn, huyện Thạch Thất, Hà Nội. Trong gia phả ghi chép đầy đủ ngày giỗ tổ tháng Ba âm lịch và quy ước giữ gìn nghề mộc truyền thống.',
         N'/media/heritage/gia-pha-1998.pdf',
         DATEADD(DAY, 10, @t0)),

        (@fam, @uTruong, N'document',
         N'Sắc phong thời Nguyễn',
         N'Tư liệu ảnh chụp sắc phong lưu giữ tại nhà thờ họ.',
         N'Bản sao sắc phong ban cho cụ tổ họ Nguyễn Văn vì có công đóng góp xây dựng đình làng và truyền dạy nghề thủ công cho dân trong vùng.',
         N'/media/heritage/fc-heritage-sac-phong.jpg',
         DATEADD(DAY, 11, @t0)),

        (@fam, @uMai, N'story',
         N'Chuyện cụ Cẩn dựng nhà thờ họ',
         N'Lời kể của bà Lê Thị Tâm, ghi lại năm 2024.',
         N'Năm 1975 cụ Cẩn trở về làng, góp gỗ và công của cả chi trưởng lẫn chi thứ để dựng lại nhà thờ họ trên nền cũ. Công việc kéo dài hai mùa, tới giỗ tổ năm 1977 mới xong phần mái. Các cột chính bằng gỗ lim được chạm khắc tinh xảo bởi chính tay các nghệ nhân trong dòng họ. Từ đó nhà thờ trở thành nơi hội tụ con cháu mỗi dịp giỗ tổ tháng Ba âm lịch.',
         NULL,
         DATEADD(DAY, 13, @t0)),

        (@fam, @uHung, N'story',
         N'Nghề mộc truyền trong họ',
         N'Ghi chép về nghề mộc ba đời tại Thạch Thất.',
         N'Nghề mộc theo họ Nguyễn Văn từ đời cụ tổ. Cụ Cẩn học nghề năm mười bốn tuổi, sau truyền cho con cháu trong chi trưởng và chi thứ. Tới nay trong họ còn hai xưởng mộc ở Thạch Thất, trong đó xưởng mộc mỹ nghệ Phúc An của chú Nguyễn Văn Phúc vẫn giữ kỹ thuật mộng gỗ cổ truyền không dùng đinh sắt.',
         NULL,
         DATEADD(DAY, 14, @t0)),

        (@fam, @uHung, N'photo',
         N'Giỗ tổ năm 2025 — chụp tập thể',
         N'Ảnh chụp đại gia đình 4 thế hệ trước sân nhà thờ họ.',
         NULL,
         N'/media/heritage/fc-heritage-gioto-2025.jpg',
         DATEADD(DAY, 12, @t0)),

        (@fam, @uHung, N'photo',
         N'Nhà thờ họ sau khi tu sửa',
         N'Ảnh chụp mặt tiền nhà thờ họ Nguyễn Văn năm 2024.',
         NULL,
         N'/media/heritage/fc-heritage-nha-tho-2024.jpg',
         DATEADD(DAY, 12, @t0)),

        (@fam, @uLan, N'photo',
         N'Bộ đục chạm của cụ Cẩn',
         N'Bộ dụng cụ nghề mộc hơn 60 năm tuổi còn giữ tại nhà thờ họ.',
         NULL,
         N'/media/heritage/fc-heritage-bo-duc-cham.jpg',
         DATEADD(DAY, 18, @t0)),

        (@fam, @uPhuc, N'story',
         N'Quy ước Quỹ khuyến học họ Nguyễn Văn',
         N'Lịch sử thành lập và mục đích Quỹ khuyến học từ năm 2010.',
         N'Quỹ khuyến học họ Nguyễn Văn được ông Nguyễn Văn Trường và ông Nguyễn Văn Phúc khởi xướng vào năm 2010 nhằm động viên tinh thần hiếu học của con cháu. Hằng năm vào tháng Tám, ban khuyến học trao thưởng cho các cháu đạt giải cấp huyện, cấp tỉnh và đỗ đại học. Nhờ đó thế hệ thứ ba trong họ có nhiều kỹ sư, bác sĩ và chuyên gia tài chính thành đạt.',
         NULL,
         DATEADD(DAY, 35, @t0)),

        (@fam, @uMinh, N'document',
         N'Bản vẽ kiến trúc tu sửa nhà thờ họ 2026',
         N'Hồ sơ kỹ thuật cải tạo sân gạch bát tràng và cổng tam quan.',
         N'Hồ sơ do kỹ sư Nguyễn Văn Minh lập tháng 10/2026, bao gồm mặt bằng sân 120 mét vuông, hệ thống thoát nước mưa và phương án bảo tồn nguyên trạng hệ vì kèo gỗ lim năm 1977.',
         N'/media/heritage/ban-ve-tu-sua-2026.pdf',
         DATEADD(DAY, 48, @t0)),

        (@fam, @uThao, N'story',
         N'Ký ức những mùa Tết xưa bên bếp lửa bà Tâm',
         N'Bài viết kỷ niệm của cháu Nguyễn Thị Thảo.',
         N'Mỗi dịp 28 Tết, cả ba chi lại quây quần tại sân nhà ông bà nội ở Thạch Thất rửa lá dong, đãi đỗ xanh và nấu nồi bánh chưng suốt đêm giao thừa. Bà Lê Thị Tâm luôn dặn con cháu dù đi làm ăn xa ở TP.HCM, Đà Nẵng hay Hải Phòng cũng phải giữ nếp kính trên nhường dưới và thương yêu đùm bọc nhau.',
         NULL,
         DATEADD(DAY, 70, @t0)),

        (@fam, @uPhuc, N'photo',
         N'Hoành phi câu đối gỗ gụ tại chính điện',
         N'Bức đại tự "Đức Lưu Quang" sơn son thếp vàng.',
         NULL,
         N'/media/heritage/fc-heritage-hoanh-phi.jpg',
         DATEADD(DAY, 85, @t0)),

        (@fam, @uTruong, N'document',
         N'Hương ước và gia huấn dòng họ Nguyễn Văn',
         N'Tám điều răn dạy về hiếu nghĩa, giữ nghề và đoàn kết.',
         N'Gia huấn nhấn mạnh bốn chữ "Hiếu - Lễ - Tín - Cần": con cháu phải hiếu thảo với ông bà cha mẹ, giữ lễ nghĩa trong xưng hô vai vế, giữ chữ tín trong nghề mộc truyền thống và cần cù học tập.',
         N'/media/heritage/huong-uoc-gia-huan.pdf',
         DATEADD(DAY, 100, @t0)),

        (@fam, @uNam, N'photo',
         N'Lễ mừng thọ cụ Lê Thị Tâm 84 tuổi',
         N'Khoảnh khắc cụ Tâm chụp ảnh cùng con cháu và hai chắt nội ngoại.',
         NULL,
         N'/media/heritage/fc-heritage-mung-tho.jpg',
         DATEADD(DAY, 208, @t0)),

        (@fam, @uHoa, N'photo',
         N'Xưởng mộc mỹ nghệ Phúc An — Chi thứ',
         N'Không gian chế tác nội thất gỗ cổ truyền tại Thạch Thất.',
         NULL,
         N'/media/heritage/fc-heritage-xuong-moc.jpg',
         DATEADD(DAY, 215, @t0)),

        (@famLe, @uTuan, N'story',
         N'Nguồn gốc họ Lê Minh vùng biển Nam Định',
         N'Ghi chép truyền thống khai khẩn đất nông nghiệp của dòng họ.',
         N'Họ Lê Minh định cư tại Nam Định từ cuối thế kỷ 19, nổi tiếng với nghề trồng lúa đặc sản và tinh thần hiếu học. Từ đường họ Lê được tu bổ khang trang năm 2015 nhờ sự chung tay của hai chi Nam Định và TP.HCM.',
         NULL,
         DATEADD(DAY, 35, @t0)),

        (@famLe, @uHa, N'photo',
         N'Từ đường họ Lê Minh tại Nam Định',
         N'Ảnh chụp từ đường nhân dịp giỗ tổ cuối năm.',
         NULL,
         N'/media/heritage/fc-heritage-leminh.jpg',
         DATEADD(DAY, 40, @t0));

    /* -----------------------------------------------------------------
       15. heritage.Honors (10 danh hiệu)
       ----------------------------------------------------------------- */

    INSERT INTO heritage.Honors (MemberId, Title, Description, DateAwarded, CreatedAt)
    VALUES
        (@mOng,    N'Người gìn giữ gia phả',            N'Có công chép tay và bảo quản cuốn gia phả dòng họ suốt nhiều thập kỷ. [Minh chứng: /media/honors/fc-honor-giapha.jpg]',      '1998-01-01', @t0),
        (@mOng,    N'Nghệ nhân mộc tiêu biểu',          N'Truyền dạy nghề mộc truyền thống cho ba thế hệ con cháu. [Minh chứng: /media/honors/fc-honor-nghenhan.jpg]',                 '2005-03-15', DATEADD(DAY, 2,   @t0)),
        (@mTruong, N'Nhà giáo ưu tú của dòng họ',       N'Hơn 30 năm cống hiến cho sự nghiệp trồng người tại Thạch Thất. [Minh chứng: /media/honors/fc-honor-nhagiao.jpg]',           '2020-11-20', DATEADD(DAY, 5,   @t0)),
        (@mTruong, N'Người sáng lập Quỹ khuyến học',    N'Khởi xướng và điều hành Quỹ khuyến học họ Nguyễn Văn từ năm 2010. [Minh chứng: /media/honors/fc-honor-khuyenhoc.jpg]',      '2022-08-20', DATEADD(DAY, 6,   @t0)),
        (@mPhuc,   N'Bàn tay vàng làng nghề Thạch Thất',N'Đạt giải thưởng sản phẩm gỗ mỹ nghệ truyền thống cấp thành phố. [Minh chứng: /media/honors/fc-honor-bantayvang.jpg]',       '2021-10-10', DATEADD(DAY, 7,   @t0)),
        (@mHung,   N'Gương mặt công nghệ trẻ tiêu biểu',N'Số hóa gia phả và xây dựng hệ thống quản trị dòng họ FamilyConnect. [Minh chứng: /media/honors/fc-honor-congnghe.jpg]',     '2025-03-15', DATEADD(DAY, 10,  @t0)),
        (@mThao,   N'Bác sĩ trẻ tận tâm',               N'Đóng góp tích cực trong công tác chăm sóc sức khỏe cộng đồng. [Minh chứng: /media/honors/fc-honor-bacsi.jpg]',              '2024-02-27', DATEADD(DAY, 11,  @t0)),
        (@mMinh,   N'Kỹ sư tình nguyện vì dòng họ',     N'Thiết kế miễn phí hồ sơ tu sửa nhà thờ họ và cổng tam quan. [Minh chứng: /media/honors/fc-honor-kysu.jpg]',                 '2026-10-20', DATEADD(DAY, 290, @t0)),
        (@mKhai,   N'Bậc tiền nhân khai lập chi họ',    N'Có công xây dựng và gắn kết họ Lê Minh tại Nam Định.',                                                                      '2015-05-01', DATEADD(DAY, 15,  @t0)),
        (@mHa,     N'Sinh viên tốt nghiệp xuất sắc',    N'Đạt bằng xuất sắc Đại học Ngoại thương, gương sáng cho thế hệ trẻ.',                                                        '2024-07-15', DATEADD(DAY, 20,  @t0));

    /* -----------------------------------------------------------------
       16. reports.AuditLog (10 bản ghi kiểm toán)
       ----------------------------------------------------------------- */

    INSERT INTO reports.AuditLog (UserId, Action, CreatedAt)
    VALUES
        (@uTruong, N'core.Families: tạo gia đình Họ Nguyễn Văn — Thạch Thất',          @t0),
        (@uTruong, N'core.MemberVerifications: duyệt Nguyễn Văn Hùng',                DATEADD(DAY, 4,   @t0)),
        (@uHung,   N'heritage.Items: tải lên ảnh giỗ tổ 2025',                        DATEADD(DAY, 12,  @t0)),
        (NULL,     N'system: chạy sao lưu cơ sở dữ liệu định kỳ',                     DATEADD(DAY, 20,  @t0)),
        (@uPhuc,   N'core.MemberVerifications: duyệt Nguyễn Văn Minh',                DATEADD(DAY, 6,   @t0)),
        (@uTruong, N'core.SystemConfigs: cập nhật cấu hình site.theme = forest',      DATEADD(DAY, 15,  @t0)),
        (@uPhuc,   N'community.Posts: đăng thông báo kế hoạch tu sửa nhà thờ họ',     DATEADD(DAY, 25,  @t0)),
        (@uTruong, N'community.ReportedContents: bỏ qua báo cáo nhầm thao tác',       DATEADD(DAY, 35,  @t0)),
        (@uTuan,   N'core.Families: khởi tạo dữ liệu gia đình Họ Lê Minh — Nam Định', DATEADD(DAY, 10,  @t0)),
        (NULL,     N'worker: gửi nhắc lịch sự kiện họp ban đại diện tu sửa',          DATEADD(DAY, 325, @t0));

    COMMIT TRANSACTION;
    PRINT N'01_seed.sql (Natural IDs): da chen xong toan bo du lieu mau.';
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

DECLARE @fam UNIQUEIDENTIFIER   = (SELECT Id FROM core.Families WHERE Name = N'Họ Nguyễn Văn — Thạch Thất');
DECLARE @famLe UNIQUEIDENTIFIER = (SELECT Id FROM core.Families WHERE Name = N'Họ Lê Minh — Nam Định');

SELECT N'core.Users'                  AS BangDuLieu, COUNT(*) AS SoDong FROM core.Users                 WHERE Email LIKE N'%@example.invalid'
UNION ALL SELECT N'core.Families',                   COUNT(*) FROM core.Families                        WHERE Id IN (@fam, @famLe)
UNION ALL SELECT N'core.Branches',                   COUNT(*) FROM core.Branches                        WHERE FamilyId IN (@fam, @famLe)
UNION ALL SELECT N'core.MemberVerifications',        COUNT(*) FROM core.MemberVerifications             WHERE MemberId IN (SELECT Id FROM genealogy.Members WHERE FamilyId IN (@fam, @famLe))
UNION ALL SELECT N'genealogy.Members',               COUNT(*) FROM genealogy.Members                    WHERE FamilyId IN (@fam, @famLe)
UNION ALL SELECT N'genealogy.Educations',            COUNT(*) FROM genealogy.Educations                 WHERE MemberId IN (SELECT Id FROM genealogy.Members WHERE FamilyId IN (@fam, @famLe))
UNION ALL SELECT N'genealogy.WorkHistories',         COUNT(*) FROM genealogy.WorkHistories              WHERE MemberId IN (SELECT Id FROM genealogy.Members WHERE FamilyId IN (@fam, @famLe))
UNION ALL SELECT N'genealogy.ParentChild',           COUNT(*) FROM genealogy.ParentChild                WHERE ParentId IN (SELECT Id FROM genealogy.Members WHERE FamilyId IN (@fam, @famLe))
UNION ALL SELECT N'genealogy.Marriages',             COUNT(*) FROM genealogy.Marriages                  WHERE Spouse1Id IN (SELECT Id FROM genealogy.Members WHERE FamilyId IN (@fam, @famLe))
UNION ALL SELECT N'community.Posts',                 COUNT(*) FROM community.Posts                      WHERE FamilyId IN (@fam, @famLe)
UNION ALL SELECT N'community.PostMedia',             COUNT(*) FROM community.PostMedia                  WHERE PostId IN (SELECT Id FROM community.Posts WHERE FamilyId IN (@fam, @famLe))
UNION ALL SELECT N'community.Comments',              COUNT(*) FROM community.Comments                   WHERE PostId IN (SELECT Id FROM community.Posts WHERE FamilyId IN (@fam, @famLe))
UNION ALL SELECT N'community.Reactions',             COUNT(*) FROM community.Reactions                  WHERE PostId IN (SELECT Id FROM community.Posts WHERE FamilyId IN (@fam, @famLe))
UNION ALL SELECT N'community.ReportedContents',      COUNT(*) FROM community.ReportedContents           WHERE ReportedBy IN (SELECT UserId FROM core.Users WHERE Email LIKE N'%@example.invalid')
UNION ALL SELECT N'community.Events',                COUNT(*) FROM community.Events                     WHERE FamilyId IN (@fam, @famLe)
UNION ALL SELECT N'community.EventParticipants',     COUNT(*) FROM community.EventParticipants          WHERE EventId IN (SELECT Id FROM community.Events WHERE FamilyId IN (@fam, @famLe))
UNION ALL SELECT N'community.EventReminders',        COUNT(*) FROM community.EventReminders             WHERE EventId IN (SELECT Id FROM community.Events WHERE FamilyId IN (@fam, @famLe))
UNION ALL SELECT N'community.EventGalleries',        COUNT(*) FROM community.EventGalleries             WHERE EventId IN (SELECT Id FROM community.Events WHERE FamilyId IN (@fam, @famLe))
UNION ALL SELECT N'heritage.Items',                  COUNT(*) FROM heritage.Items                       WHERE FamilyId IN (@fam, @famLe)
UNION ALL SELECT N'heritage.Honors',                 COUNT(*) FROM heritage.Honors                      WHERE MemberId IN (SELECT Id FROM genealogy.Members WHERE FamilyId IN (@fam, @famLe))
UNION ALL SELECT N'reports.AuditLog',                COUNT(*) FROM reports.AuditLog                     WHERE UserId IN (SELECT UserId FROM core.Users WHERE Email LIKE N'%@example.invalid') OR UserId IS NULL;
GO