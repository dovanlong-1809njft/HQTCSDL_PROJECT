USE [$(DB_NAME)];
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* =====================================================================
   1. Stored Procedure: heritage.usp_UpsertKnowledgeChunk
   Thêm mới hoặc cập nhật (MERGE) một đoạn văn bản (Chunk) kèm mảng
   Vector nhúng (EmbeddingJson) và bản tóm tắt (SummaryText) vào bảng
   heritage.KnowledgeChunks trong một giao tác an toàn.
   ===================================================================== */
CREATE OR ALTER PROCEDURE [heritage].[usp_UpsertKnowledgeChunk]
    @FamilyId      UNIQUEIDENTIFIER,
    @SourceType    NVARCHAR(20),            -- 'post', 'heritage', hoặc 'member'
    @SourceId      UNIQUEIDENTIFIER,        -- Id bản ghi gốc
    @ChunkIndex    INT = 0,                 -- Thứ tự đoạn cắt (0, 1, 2...)
    @ChunkText     NVARCHAR(2000),          -- Nội dung văn bản gốc của đoạn
    @EmbeddingJson NVARCHAR(MAX),           -- Chuỗi JSON mảng số thực '[0.12, -0.34, ...]'
    @SummaryText   NVARCHAR(1000) = NULL    -- Bản tóm tắt ngắn do AI tạo (tùy chọn)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @SourceType NOT IN (N'post', N'heritage', N'member')
        THROW 50711, N'SourceType không hợp lệ (chỉ nhận post, heritage, hoặc member).', 1;

    IF @ChunkText IS NULL OR LEN(LTRIM(RTRIM(@ChunkText))) = 0
        THROW 50712, N'ChunkText không được để trống.', 1;

    IF @EmbeddingJson IS NULL OR ISJSON(@EmbeddingJson) <> 1
        THROW 50713, N'EmbeddingJson phải là chuỗi mảng JSON hợp lệ.', 1;

    BEGIN TRY
        BEGIN TRAN;

        DECLARE @OutputTable TABLE ([Id] UNIQUEIDENTIFIER, [ActionTaken] NVARCHAR(10));

        MERGE INTO [heritage].[KnowledgeChunks] AS target
        USING (
            SELECT
                @FamilyId      AS [FamilyId],
                @SourceType    AS [SourceType],
                @SourceId      AS [SourceId],
                @ChunkIndex    AS [ChunkIndex],
                @ChunkText     AS [ChunkText],
                @SummaryText   AS [SummaryText],
                @EmbeddingJson AS [EmbeddingJson]
        ) AS source
        ON  target.[SourceType] = source.[SourceType]
        AND target.[SourceId]   = source.[SourceId]
        AND target.[ChunkIndex] = source.[ChunkIndex]

        WHEN MATCHED THEN
            UPDATE SET
                target.[FamilyId]      = source.[FamilyId],
                target.[ChunkText]     = source.[ChunkText],
                target.[SummaryText]   = COALESCE(source.[SummaryText], target.[SummaryText]),
                target.[EmbeddingJson] = source.[EmbeddingJson],
                target.[SyncStatus]    = N'synced',
                target.[UpdatedAt]     = SYSUTCDATETIME()

        WHEN NOT MATCHED THEN
            INSERT ([FamilyId], [SourceType], [SourceId], [ChunkIndex], [ChunkText], [SummaryText], [EmbeddingJson], [SyncStatus], [UpdatedAt])
            VALUES (source.[FamilyId], source.[SourceType], source.[SourceId], source.[ChunkIndex], source.[ChunkText], source.[SummaryText], source.[EmbeddingJson], N'synced', SYSUTCDATETIME())

        OUTPUT inserted.[Id], $action INTO @OutputTable;

        COMMIT TRAN;

        SELECT [Id] AS [ChunkId], [ActionTaken] FROM @OutputTable;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRAN;
        THROW;
    END CATCH;
END;
GO

/* =====================================================================
   2. Stored Procedure: heritage.usp_ClearStaleKnowledgeChunks
   Dọn dẹp các đoạn Chunk thừa (ChunkIndex >= @KeepChunkCount) sau khi
   một Bài viết hoặc Tư liệu di sản được cắt đoạn lại.
   ===================================================================== */
CREATE OR ALTER PROCEDURE [heritage].[usp_ClearStaleKnowledgeChunks]
    @SourceType     NVARCHAR(20),
    @SourceId       UNIQUEIDENTIFIER,
    @KeepChunkCount INT = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DELETE FROM [heritage].[KnowledgeChunks]
    WHERE [SourceType] = @SourceType
      AND [SourceId]   = @SourceId
      AND [ChunkIndex] >= @KeepChunkCount;

    SELECT @@ROWCOUNT AS [DeletedChunkCount];
END;
GO

/* =====================================================================
   3. Stored Procedure: heritage.usp_SemanticSearch
   Tìm kiếm ngữ nghĩa (Semantic Vector Search) bằng hàm T-SQL
   heritage.fn_CosineSimilarity. Trả về Top-K đoạn văn bản (mặc định Top 3)
   trong cùng FamilyId có điểm tương đồng Cosine cao nhất (>= @MinScore).
   ===================================================================== */
CREATE OR ALTER PROCEDURE [heritage].[usp_SemanticSearch]
    @FamilyId        UNIQUEIDENTIFIER,
    @QueryVectorJson NVARCHAR(MAX),
    @TopK            INT = 3,
    @MinScore        FLOAT = 0.30,
    @SourceType      NVARCHAR(20) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    IF @FamilyId IS NULL
        THROW 50721, N'FamilyId không được để trống.', 1;

    IF @QueryVectorJson IS NULL OR ISJSON(@QueryVectorJson) <> 1
        THROW 50722, N'QueryVectorJson phải là chuỗi mảng JSON hợp lệ.', 1;

    IF @TopK IS NULL OR @TopK < 1
        SET @TopK = 3;
    IF @TopK > 20
        SET @TopK = 20;

    IF @MinScore IS NULL
        SET @MinScore = 0.30;

    ;WITH ScoredChunks AS
    (
        SELECT
            kc.[Id]            AS [ChunkId],
            kc.[FamilyId]      AS [FamilyId],
            kc.[SourceType]    AS [SourceType],
            kc.[SourceId]      AS [SourceId],
            COALESCE(
                hi.[Title],
                m.[FullName],
                CONCAT(N'Bài viết cộng đồng #', LEFT(CONVERT(NVARCHAR(36), kc.[SourceId]), 8))
            )                  AS [SourceTitle],
            kc.[ChunkIndex]    AS [ChunkIndex],
            kc.[ChunkText]     AS [ChunkText],
            kc.[SummaryText]   AS [SummaryText],
            [heritage].[fn_CosineSimilarity](@QueryVectorJson, kc.[EmbeddingJson]) AS [SimilarityScore],
            kc.[UpdatedAt]     AS [UpdatedAt]
        FROM [heritage].[KnowledgeChunks] AS kc
        LEFT JOIN [heritage].[Items] AS hi
            ON kc.[SourceType] = N'heritage' AND hi.[Id] = kc.[SourceId]
        LEFT JOIN [genealogy].[Members] AS m
            ON kc.[SourceType] = N'member' AND m.[Id] = kc.[SourceId]
        WHERE kc.[FamilyId] = @FamilyId
          AND kc.[SyncStatus] = N'synced'
          AND kc.[EmbeddingJson] IS NOT NULL
          AND (@SourceType IS NULL OR kc.[SourceType] = @SourceType)
    )
    SELECT TOP (@TopK)
        [ChunkId],
        [FamilyId],
        [SourceType],
        [SourceId],
        [SourceTitle],
        [ChunkIndex],
        [ChunkText],
        [SummaryText],
        ROUND([SimilarityScore], 6) AS [SimilarityScore],
        [UpdatedAt]
    FROM ScoredChunks
    WHERE [SimilarityScore] IS NOT NULL
      AND [SimilarityScore] >= @MinScore
    ORDER BY [SimilarityScore] DESC, [ChunkIndex] ASC;
END;
GO

CREATE OR ALTER PROCEDURE [genealogy].[usp_FindRelationshipPath]
    @MemberAId UNIQUEIDENTIFIER,
    @MemberBId UNIQUEIDENTIFIER
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @MemberAId IS NULL OR @MemberBId IS NULL
        THROW 50731, N'MemberAId và MemberBId không được để trống.', 1;

    DECLARE
        @FamilyA     UNIQUEIDENTIFIER,
        @FamilyB     UNIQUEIDENTIFIER,
        @NameA       NVARCHAR(200),
        @NameB       NVARCHAR(200),
        @GenderA     NVARCHAR(10),
        @GenderB     NVARCHAR(10),
        @BirthA      DATE,
        @BirthB      DATE,
        @BranchNameA NVARCHAR(200),
        @BranchNameB NVARCHAR(200);

    SELECT
        @FamilyA     = m.[FamilyId],
        @NameA       = m.[FullName],
        @GenderA     = m.[Gender],
        @BirthA      = m.[BirthDate],
        @BranchNameA = b.[Name]
    FROM [genealogy].[Members] AS m
    LEFT JOIN [core].[Branches] AS b ON b.[Id] = m.[BranchId]
    WHERE m.[Id] = @MemberAId;

    SELECT
        @FamilyB     = m.[FamilyId],
        @NameB       = m.[FullName],
        @GenderB     = m.[Gender],
        @BirthB      = m.[BirthDate],
        @BranchNameB = b.[Name]
    FROM [genealogy].[Members] AS m
    LEFT JOIN [core].[Branches] AS b ON b.[Id] = m.[BranchId]
    WHERE m.[Id] = @MemberBId;

    IF @NameA IS NULL OR @NameB IS NULL
        THROW 50732, N'Một hoặc cả hai thành viên không tồn tại trong gia phả.', 1;

    -- Đảm bảo bảng bao đóng MemberClosure luôn đầy đủ
    IF EXISTS (
        SELECT 1
        FROM [genealogy].[Members] AS m
        WHERE m.[FamilyId] IN (@FamilyA, @FamilyB)
          AND NOT EXISTS (
              SELECT 1 FROM [genealogy].[MemberClosure] AS mc
              WHERE mc.[AncestorId] = m.[Id] AND mc.[DescendantId] = m.[Id]
          )
    )
    OR EXISTS (
        SELECT 1
        FROM [genealogy].[ParentChild] AS pc
        INNER JOIN [genealogy].[Members] AS m ON m.[Id] = pc.[ParentId]
        WHERE m.[FamilyId] IN (@FamilyA, @FamilyB)
          AND NOT EXISTS (
              SELECT 1 FROM [genealogy].[MemberClosure] AS mc
              WHERE mc.[AncestorId] = pc.[ParentId] AND mc.[DescendantId] = pc.[ChildId]
          )
    )
    BEGIN
        ;WITH ClosureTree AS (
            SELECT m.[Id] AS [AncestorId], m.[Id] AS [DescendantId], 0 AS [Depth]
            FROM [genealogy].[Members] AS m
            WHERE m.[FamilyId] IN (@FamilyA, @FamilyB)
            UNION ALL
            SELECT ct.[AncestorId], pc.[ChildId], ct.[Depth] + 1
            FROM ClosureTree AS ct
            INNER JOIN [genealogy].[ParentChild] AS pc ON pc.[ParentId] = ct.[DescendantId]
            WHERE ct.[Depth] < 30
        ),
        MinClosure AS (
            SELECT [AncestorId], [DescendantId], MIN([Depth]) AS [Depth]
            FROM ClosureTree
            GROUP BY [AncestorId], [DescendantId]
        )
        MERGE INTO [genealogy].[MemberClosure] AS target
        USING MinClosure AS source
        ON target.[AncestorId] = source.[AncestorId] AND target.[DescendantId] = source.[DescendantId]
        WHEN MATCHED AND source.[Depth] < target.[Depth] THEN UPDATE SET target.[Depth] = source.[Depth]
        WHEN NOT MATCHED THEN INSERT ([AncestorId], [DescendantId], [Depth]) VALUES (source.[AncestorId], source.[DescendantId], source.[Depth]);
    END;

    -- Trường hợp 1: Chính bản thân
    IF @MemberAId = @MemberBId
    BEGIN
        SELECT
            @MemberAId AS [MemberAId], @NameA AS [MemberAName], @GenderA AS [MemberAGender], @BirthA AS [MemberABirthDate], @BranchNameA AS [MemberABranchName],
            @MemberBId AS [MemberBId], @NameB AS [MemberBName], @GenderB AS [MemberBGender], @BirthB AS [MemberBBirthDate], @BranchNameB AS [MemberBBranchName],
            CAST(N'self' AS NVARCHAR(30)) AS [RelationshipCategory],
            @MemberAId AS [CommonAncestorId], @NameA AS [CommonAncestorName],
            0 AS [DepthFromAncestorToA], 0 AS [DepthFromAncestorToB], 0 AS [TotalGenerationDistance],
            @NameA AS [PathFromAncestorToA], @NameB AS [PathFromAncestorToB],
            [genealogy].[fn_ResolveVietnameseKinship](0, 0, @GenderA, @GenderB, NULL, NULL) AS [SuggestedKinship];
        RETURN;
    END;

    -- Trường hợp 2: Vợ - Chồng trực tiếp
    DECLARE @MarriedDate DATE = NULL;
    SELECT TOP (1) @MarriedDate = mr.[MarriedDate]
    FROM [genealogy].[Marriages] AS mr
    WHERE (mr.[Spouse1Id] = @MemberAId AND mr.[Spouse2Id] = @MemberBId)
       OR (mr.[Spouse1Id] = @MemberBId AND mr.[Spouse2Id] = @MemberAId);

    IF @MarriedDate IS NOT NULL OR EXISTS (
        SELECT 1 FROM [genealogy].[Marriages] AS mr
        WHERE (mr.[Spouse1Id] = @MemberAId AND mr.[Spouse2Id] = @MemberBId)
           OR (mr.[Spouse1Id] = @MemberBId AND mr.[Spouse2Id] = @MemberAId)
    )
    BEGIN
        DECLARE @MarriageNote NVARCHAR(100) = CASE
            WHEN @MarriedDate IS NOT NULL THEN CONCAT(N'kết hôn ngày ', CONVERT(NVARCHAR(10), @MarriedDate, 120))
            ELSE NULL
        END;

        SELECT
            @MemberAId AS [MemberAId], @NameA AS [MemberAName], @GenderA AS [MemberAGender], @BirthA AS [MemberABirthDate], @BranchNameA AS [MemberABranchName],
            @MemberBId AS [MemberBId], @NameB AS [MemberBName], @GenderB AS [MemberBGender], @BirthB AS [MemberBBirthDate], @BranchNameB AS [MemberBBranchName],
            CAST(N'marriage' AS NVARCHAR(30)) AS [RelationshipCategory],
            CAST(NULL AS UNIQUEIDENTIFIER) AS [CommonAncestorId], CAST(NULL AS NVARCHAR(200)) AS [CommonAncestorName],
            0 AS [DepthFromAncestorToA], 0 AS [DepthFromAncestorToB], 0 AS [TotalGenerationDistance],
            CONCAT(@NameA, N' <==> ', @NameB) AS [PathFromAncestorToA],
            CONCAT(@NameB, N' <==> ', @NameA) AS [PathFromAncestorToB],
            [genealogy].[fn_ResolveAffinalKinship](N'DIRECT', 0, 0, @GenderA, @GenderB, NULL, NULL, NULL, NULL, @MarriageNote) AS [SuggestedKinship];
        RETURN;
    END;

    -- Biến dùng chung cho Case 3 (Huyết thống) & Case 4 (Hôn nhân dâu/rể)
    DECLARE
        @CommonAncestorId   UNIQUEIDENTIFIER = NULL,
        @CommonAncestorName NVARCHAR(200)    = NULL,
        @DepthA             INT              = NULL,
        @DepthB             INT              = NULL,
        @ParentSideGender   NVARCHAR(10)     = NULL,
        @IsBBranchSenior    BIT              = NULL,
        @BranchHeadABirth   DATE             = NULL,
        @BranchHeadBBirth   DATE             = NULL;

    -- Trường hợp 3: Quan hệ huyết thống trực hệ hoặc bàng hệ
    SELECT TOP (1)
        @CommonAncestorId   = ca.[AncestorId],
        @CommonAncestorName = anc.[FullName],
        @DepthA             = ca.[Depth],
        @DepthB             = cb.[Depth]
    FROM [genealogy].[MemberClosure] AS ca
    INNER JOIN [genealogy].[MemberClosure] AS cb ON cb.[AncestorId] = ca.[AncestorId]
    INNER JOIN [genealogy].[Members] AS anc ON anc.[Id] = ca.[AncestorId]
    WHERE ca.[DescendantId] = @MemberAId
      AND cb.[DescendantId] = @MemberBId
    ORDER BY (ca.[Depth] + cb.[Depth]) ASC, ca.[Depth] ASC, anc.[BirthDate] ASC;

    IF @CommonAncestorId IS NOT NULL
    BEGIN
        DECLARE @PathToA NVARCHAR(1000) = @CommonAncestorName;
        DECLARE @PathToB NVARCHAR(1000) = @CommonAncestorName;

        SELECT @PathToA = STRING_AGG(m.[FullName], N' -> ') WITHIN GROUP (ORDER BY cUp.[Depth] ASC)
        FROM [genealogy].[MemberClosure] AS cUp
        INNER JOIN [genealogy].[MemberClosure] AS cDown ON cDown.[AncestorId] = cUp.[DescendantId]
        INNER JOIN [genealogy].[Members] AS m ON m.[Id] = cUp.[DescendantId]
        WHERE cUp.[AncestorId] = @CommonAncestorId AND cDown.[DescendantId] = @MemberAId
          AND (cUp.[Depth] + cDown.[Depth]) = @DepthA;

        SELECT @PathToB = STRING_AGG(m.[FullName], N' -> ') WITHIN GROUP (ORDER BY cUp.[Depth] ASC)
        FROM [genealogy].[MemberClosure] AS cUp
        INNER JOIN [genealogy].[MemberClosure] AS cDown ON cDown.[AncestorId] = cUp.[DescendantId]
        INNER JOIN [genealogy].[Members] AS m ON m.[Id] = cUp.[DescendantId]
        WHERE cUp.[AncestorId] = @CommonAncestorId AND cDown.[DescendantId] = @MemberBId
          AND (cUp.[Depth] + cDown.[Depth]) = @DepthB;

        -- Xác định Bên Nội / Bên Ngoại từ giới tính cha/mẹ của nhánh vai dưới
        IF @DepthA >= 2 AND @DepthA > @DepthB
        BEGIN
            SELECT TOP (1) @ParentSideGender = p.[Gender]
            FROM [genealogy].[MemberClosure] AS cUp
            INNER JOIN [genealogy].[MemberClosure] AS cDown ON cDown.[AncestorId] = cUp.[DescendantId]
            INNER JOIN [genealogy].[Members] AS p ON p.[Id] = cUp.[DescendantId]
            WHERE cUp.[AncestorId] = @CommonAncestorId AND cDown.[DescendantId] = @MemberAId
              AND (cUp.[Depth] + cDown.[Depth]) = @DepthA
              AND ((@DepthA = 3 AND @DepthB = 1 AND cUp.[Depth] = 1) OR (NOT (@DepthA = 3 AND @DepthB = 1) AND cDown.[Depth] = 1));
        END
        ELSE IF @DepthB >= 2 AND @DepthB > @DepthA
        BEGIN
            SELECT TOP (1) @ParentSideGender = p.[Gender]
            FROM [genealogy].[MemberClosure] AS cUp
            INNER JOIN [genealogy].[MemberClosure] AS cDown ON cDown.[AncestorId] = cUp.[DescendantId]
            INNER JOIN [genealogy].[Members] AS p ON p.[Id] = cUp.[DescendantId]
            WHERE cUp.[AncestorId] = @CommonAncestorId AND cDown.[DescendantId] = @MemberBId
              AND (cUp.[Depth] + cDown.[Depth]) = @DepthB
              AND ((@DepthB = 3 AND @DepthA = 1 AND cUp.[Depth] = 1) OR (NOT (@DepthB = 3 AND @DepthA = 1) AND cDown.[Depth] = 1));
        END;

        -- Xác định thứ bậc vai trên/dưới dựa vào nhánh phân tách đầu tiên dưới LCA (Depth = 1)
        IF @DepthA >= 1 AND @DepthB >= 1
        BEGIN
            SELECT TOP (1) @BranchHeadABirth = m.[BirthDate]
            FROM [genealogy].[MemberClosure] AS cUp
            INNER JOIN [genealogy].[MemberClosure] AS cDown ON cDown.[AncestorId] = cUp.[DescendantId]
            INNER JOIN [genealogy].[Members] AS m ON m.[Id] = cUp.[DescendantId]
            WHERE cUp.[AncestorId] = @CommonAncestorId AND cUp.[Depth] = 1
              AND cDown.[DescendantId] = @MemberAId AND cDown.[Depth] = @DepthA - 1;

            SELECT TOP (1) @BranchHeadBBirth = m.[BirthDate]
            FROM [genealogy].[MemberClosure] AS cUp
            INNER JOIN [genealogy].[MemberClosure] AS cDown ON cDown.[AncestorId] = cUp.[DescendantId]
            INNER JOIN [genealogy].[Members] AS m ON m.[Id] = cUp.[DescendantId]
            WHERE cUp.[AncestorId] = @CommonAncestorId AND cUp.[Depth] = 1
              AND cDown.[DescendantId] = @MemberBId AND cDown.[Depth] = @DepthB - 1;

            SET @IsBBranchSenior = CASE
                WHEN @BranchHeadBBirth IS NOT NULL AND @BranchHeadABirth IS NOT NULL AND @BranchHeadBBirth < @BranchHeadABirth THEN CAST(1 AS BIT)
                WHEN @BranchHeadBBirth IS NOT NULL AND @BranchHeadABirth IS NOT NULL AND @BranchHeadBBirth > @BranchHeadABirth THEN CAST(0 AS BIT)
                WHEN @BirthB IS NOT NULL AND @BirthA IS NOT NULL AND @BirthB < @BirthA THEN CAST(1 AS BIT)
                WHEN @BirthB IS NOT NULL AND @BirthA IS NOT NULL AND @BirthB > @BirthA THEN CAST(0 AS BIT)
                ELSE NULL
            END;
        END;

        SELECT
            @MemberAId AS [MemberAId], @NameA AS [MemberAName], @GenderA AS [MemberAGender], @BirthA AS [MemberABirthDate], @BranchNameA AS [MemberABranchName],
            @MemberBId AS [MemberBId], @NameB AS [MemberBName], @GenderB AS [MemberBGender], @BirthB AS [MemberBBirthDate], @BranchNameB AS [MemberBBranchName],
            CASE WHEN @DepthA = 0 OR @DepthB = 0 THEN CAST(N'direct_lineage' AS NVARCHAR(30)) ELSE CAST(N'collateral_bloodline' AS NVARCHAR(30)) END AS [RelationshipCategory],
            @CommonAncestorId AS [CommonAncestorId], @CommonAncestorName AS [CommonAncestorName],
            @DepthA AS [DepthFromAncestorToA], @DepthB AS [DepthFromAncestorToB], (@DepthA + @DepthB) AS [TotalGenerationDistance],
            ISNULL(@PathToA, @NameA) AS [PathFromAncestorToA],
            ISNULL(@PathToB, @NameB) AS [PathFromAncestorToB],
            [genealogy].[fn_ResolveVietnameseKinship](@DepthA, @DepthB, @GenderA, @GenderB, @ParentSideGender, @IsBBranchSenior) AS [SuggestedKinship];
        RETURN;
    END;

    -- Trường hợp 4: Quan hệ qua Hôn nhân (1 phía: Dâu/Rể & nhà chồng/vợ; 2 phía: Bạn dâu / Đồng hao)
    DECLARE
        @SpouseSide        NVARCHAR(10)     = NULL,
        @BloodNodeA        UNIQUEIDENTIFIER = NULL,
        @BloodNodeB        UNIQUEIDENTIFIER = NULL,
        @SpouseAName       NVARCHAR(200)    = NULL,
        @SpouseAGender     NVARCHAR(10)     = NULL,
        @SpouseABirth      DATE             = NULL,
        @SpouseBName       NVARCHAR(200)    = NULL,
        @SpouseBGender     NVARCHAR(10)     = NULL,
        @SpouseBBirth      DATE             = NULL,
        @AffinalAncestorId UNIQUEIDENTIFIER = NULL,
        @AffinalAncestor   NVARCHAR(200)    = NULL,
        @AffinalDepthA     INT              = NULL,
        @AffinalDepthB     INT              = NULL;

    -- 4A: B kết hôn với người SB có huyết thống với A
    SELECT TOP (1)
        @SpouseSide        = N'B',
        @BloodNodeA        = @MemberAId,
        @BloodNodeB        = sb.[Id],
        @SpouseBName       = sb.[FullName],
        @SpouseBGender     = sb.[Gender],
        @SpouseBBirth      = sb.[BirthDate],
        @AffinalAncestorId = ca.[AncestorId],
        @AffinalAncestor   = anc.[FullName],
        @AffinalDepthA     = ca.[Depth],
        @AffinalDepthB     = csb.[Depth]
    FROM [genealogy].[Marriages] AS mr
    INNER JOIN [genealogy].[Members] AS sb
        ON sb.[Id] = CASE WHEN mr.[Spouse1Id] = @MemberBId THEN mr.[Spouse2Id] ELSE mr.[Spouse1Id] END
    INNER JOIN [genealogy].[MemberClosure] AS ca ON ca.[DescendantId] = @MemberAId
    INNER JOIN [genealogy].[MemberClosure] AS csb ON csb.[AncestorId] = ca.[AncestorId] AND csb.[DescendantId] = sb.[Id]
    INNER JOIN [genealogy].[Members] AS anc ON anc.[Id] = ca.[AncestorId]
    WHERE mr.[Spouse1Id] = @MemberBId OR mr.[Spouse2Id] = @MemberBId
    ORDER BY (ca.[Depth] + csb.[Depth]) ASC, anc.[BirthDate] ASC;

    -- 4B: A kết hôn với người SA có huyết thống với B
    IF @SpouseSide IS NULL
    BEGIN
        SELECT TOP (1)
            @SpouseSide        = N'A',
            @BloodNodeA        = sa.[Id],
            @BloodNodeB        = @MemberBId,
            @SpouseAName       = sa.[FullName],
            @SpouseAGender     = sa.[Gender],
            @SpouseABirth      = sa.[BirthDate],
            @AffinalAncestorId = cb.[AncestorId],
            @AffinalAncestor   = anc.[FullName],
            @AffinalDepthA     = csa.[Depth],
            @AffinalDepthB     = cb.[Depth]
        FROM [genealogy].[Marriages] AS mr
        INNER JOIN [genealogy].[Members] AS sa
            ON sa.[Id] = CASE WHEN mr.[Spouse1Id] = @MemberAId THEN mr.[Spouse2Id] ELSE mr.[Spouse1Id] END
        INNER JOIN [genealogy].[MemberClosure] AS cb ON cb.[DescendantId] = @MemberBId
        INNER JOIN [genealogy].[MemberClosure] AS csa ON csa.[AncestorId] = cb.[AncestorId] AND csa.[DescendantId] = sa.[Id]
        INNER JOIN [genealogy].[Members] AS anc ON anc.[Id] = cb.[AncestorId]
        WHERE mr.[Spouse1Id] = @MemberAId OR mr.[Spouse2Id] = @MemberAId
        ORDER BY (csa.[Depth] + cb.[Depth]) ASC, anc.[BirthDate] ASC;
    END;

    -- 4C: Cả A và B đều kết hôn vào họ (SA và SB có huyết thống với nhau -> Bạn dâu, Đồng hao...)
    IF @SpouseSide IS NULL
    BEGIN
        SELECT TOP (1)
            @SpouseSide        = N'BOTH',
            @BloodNodeA        = sa.[Id],
            @BloodNodeB        = sb.[Id],
            @SpouseAName       = sa.[FullName],
            @SpouseAGender     = sa.[Gender],
            @SpouseABirth      = sa.[BirthDate],
            @SpouseBName       = sb.[FullName],
            @SpouseBGender     = sb.[Gender],
            @SpouseBBirth      = sb.[BirthDate],
            @AffinalAncestorId = csa.[AncestorId],
            @AffinalAncestor   = anc.[FullName],
            @AffinalDepthA     = csa.[Depth],
            @AffinalDepthB     = csb.[Depth]
        FROM [genealogy].[Marriages] AS mrA
        INNER JOIN [genealogy].[Members] AS sa
            ON sa.[Id] = CASE WHEN mrA.[Spouse1Id] = @MemberAId THEN mrA.[Spouse2Id] ELSE mrA.[Spouse1Id] END
        INNER JOIN [genealogy].[Marriages] AS mrB
            ON mrB.[Spouse1Id] = @MemberBId OR mrB.[Spouse2Id] = @MemberBId
        INNER JOIN [genealogy].[Members] AS sb
            ON sb.[Id] = CASE WHEN mrB.[Spouse1Id] = @MemberBId THEN mrB.[Spouse2Id] ELSE mrB.[Spouse1Id] END
        INNER JOIN [genealogy].[MemberClosure] AS csa ON csa.[DescendantId] = sa.[Id]
        INNER JOIN [genealogy].[MemberClosure] AS csb ON csb.[AncestorId] = csa.[AncestorId] AND csb.[DescendantId] = sb.[Id]
        INNER JOIN [genealogy].[Members] AS anc ON anc.[Id] = csa.[AncestorId]
        WHERE mrA.[Spouse1Id] = @MemberAId OR mrA.[Spouse2Id] = @MemberAId
        ORDER BY (csa.[Depth] + csb.[Depth]) ASC, anc.[BirthDate] ASC;
    END;

    IF @SpouseSide IS NOT NULL
    BEGIN
        -- Tính Bên Nội / Bên Ngoại giữa cặp nút huyết thống @BloodNodeA và @BloodNodeB
        IF @AffinalDepthA >= 2 AND @AffinalDepthA > @AffinalDepthB
        BEGIN
            SELECT TOP (1) @ParentSideGender = p.[Gender]
            FROM [genealogy].[MemberClosure] AS cUp
            INNER JOIN [genealogy].[MemberClosure] AS cDown ON cDown.[AncestorId] = cUp.[DescendantId]
            INNER JOIN [genealogy].[Members] AS p ON p.[Id] = cUp.[DescendantId]
            WHERE cUp.[AncestorId] = @AffinalAncestorId AND cDown.[DescendantId] = @BloodNodeA
              AND (cUp.[Depth] + cDown.[Depth]) = @AffinalDepthA AND cDown.[Depth] = 1;
        END
        ELSE IF @AffinalDepthB >= 2 AND @AffinalDepthB > @AffinalDepthA
        BEGIN
            SELECT TOP (1) @ParentSideGender = p.[Gender]
            FROM [genealogy].[MemberClosure] AS cUp
            INNER JOIN [genealogy].[MemberClosure] AS cDown ON cDown.[AncestorId] = cUp.[DescendantId]
            INNER JOIN [genealogy].[Members] AS p ON p.[Id] = cUp.[DescendantId]
            WHERE cUp.[AncestorId] = @AffinalAncestorId AND cDown.[DescendantId] = @BloodNodeB
              AND (cUp.[Depth] + cDown.[Depth]) = @AffinalDepthB AND cDown.[Depth] = 1;
        END;

        -- Tính thứ bậc vai trên/dưới giữa hai nhánh huyết thống dưới @AffinalAncestorId
        IF @AffinalDepthA >= 1 AND @AffinalDepthB >= 1
        BEGIN
            SELECT TOP (1) @BranchHeadABirth = m.[BirthDate]
            FROM [genealogy].[MemberClosure] AS cUp
            INNER JOIN [genealogy].[MemberClosure] AS cDown ON cDown.[AncestorId] = cUp.[DescendantId]
            INNER JOIN [genealogy].[Members] AS m ON m.[Id] = cUp.[DescendantId]
            WHERE cUp.[AncestorId] = @AffinalAncestorId AND cUp.[Depth] = 1
              AND cDown.[DescendantId] = @BloodNodeA AND cDown.[Depth] = @AffinalDepthA - 1;

            SELECT TOP (1) @BranchHeadBBirth = m.[BirthDate]
            FROM [genealogy].[MemberClosure] AS cUp
            INNER JOIN [genealogy].[MemberClosure] AS cDown ON cDown.[AncestorId] = cUp.[DescendantId]
            INNER JOIN [genealogy].[Members] AS m ON m.[Id] = cUp.[DescendantId]
            WHERE cUp.[AncestorId] = @AffinalAncestorId AND cUp.[Depth] = 1
              AND cDown.[DescendantId] = @BloodNodeB AND cDown.[Depth] = @AffinalDepthB - 1;

            DECLARE @CompareBirthA DATE = COALESCE(@BranchHeadABirth, @SpouseABirth, @BirthA);
            DECLARE @CompareBirthB DATE = COALESCE(@BranchHeadBBirth, @SpouseBBirth, @BirthB);

            SET @IsBBranchSenior = CASE
                WHEN @CompareBirthB IS NOT NULL AND @CompareBirthA IS NOT NULL AND @CompareBirthB < @CompareBirthA THEN CAST(1 AS BIT)
                WHEN @CompareBirthB IS NOT NULL AND @CompareBirthA IS NOT NULL AND @CompareBirthB > @CompareBirthA THEN CAST(0 AS BIT)
                ELSE NULL
            END;
        END;

        DECLARE @AffinalPathA NVARCHAR(1000) = @AffinalAncestor;
        DECLARE @AffinalPathB NVARCHAR(1000) = @AffinalAncestor;

        SELECT @AffinalPathA = STRING_AGG(m.[FullName], N' -> ') WITHIN GROUP (ORDER BY cUp.[Depth] ASC)
        FROM [genealogy].[MemberClosure] AS cUp
        INNER JOIN [genealogy].[MemberClosure] AS cDown ON cDown.[AncestorId] = cUp.[DescendantId]
        INNER JOIN [genealogy].[Members] AS m ON m.[Id] = cUp.[DescendantId]
        WHERE cUp.[AncestorId] = @AffinalAncestorId AND cDown.[DescendantId] = @BloodNodeA
          AND (cUp.[Depth] + cDown.[Depth]) = @AffinalDepthA;

        SELECT @AffinalPathB = STRING_AGG(m.[FullName], N' -> ') WITHIN GROUP (ORDER BY cUp.[Depth] ASC)
        FROM [genealogy].[MemberClosure] AS cUp
        INNER JOIN [genealogy].[MemberClosure] AS cDown ON cDown.[AncestorId] = cUp.[DescendantId]
        INNER JOIN [genealogy].[Members] AS m ON m.[Id] = cUp.[DescendantId]
        WHERE cUp.[AncestorId] = @AffinalAncestorId AND cDown.[DescendantId] = @BloodNodeB
          AND (cUp.[Depth] + cDown.[Depth]) = @AffinalDepthB;

        DECLARE @BridgeInfo NVARCHAR(200) = CASE @SpouseSide
            WHEN N'A'    THEN @SpouseAName
            WHEN N'B'    THEN @SpouseBName
            WHEN N'BOTH' THEN CONCAT(@SpouseAName, N' & ', @SpouseBName)
        END;

        SELECT
            @MemberAId AS [MemberAId], @NameA AS [MemberAName], @GenderA AS [MemberAGender], @BirthA AS [MemberABirthDate], @BranchNameA AS [MemberABranchName],
            @MemberBId AS [MemberBId], @NameB AS [MemberBName], @GenderB AS [MemberBGender], @BirthB AS [MemberBBirthDate], @BranchNameB AS [MemberBBranchName],
            CAST(N'affinal_in_law' AS NVARCHAR(30)) AS [RelationshipCategory],
            @AffinalAncestorId AS [CommonAncestorId], @AffinalAncestor AS [CommonAncestorName],
            @AffinalDepthA AS [DepthFromAncestorToA], @AffinalDepthB AS [DepthFromAncestorToB],
            (@AffinalDepthA + @AffinalDepthB) AS [TotalGenerationDistance],
            CASE WHEN @SpouseSide IN (N'A', N'BOTH')
                 THEN CONCAT(ISNULL(@AffinalPathA, @SpouseAName), N' <==> ', @NameA)
                 ELSE ISNULL(@AffinalPathA, @NameA)
            END AS [PathFromAncestorToA],
            CASE WHEN @SpouseSide IN (N'B', N'BOTH')
                 THEN CONCAT(ISNULL(@AffinalPathB, @SpouseBName), N' <==> ', @NameB)
                 ELSE ISNULL(@AffinalPathB, @NameB)
            END AS [PathFromAncestorToB],
            [genealogy].[fn_ResolveAffinalKinship](
                @SpouseSide, @AffinalDepthA, @AffinalDepthB,
                @GenderA, @GenderB, @SpouseAGender, @SpouseBGender,
                @ParentSideGender, @IsBBranchSenior, @BridgeInfo
            ) AS [SuggestedKinship];
        RETURN;
    END;

    -- Trường hợp 5: Chưa tìm thấy đường nối
    SELECT
        @MemberAId AS [MemberAId], @NameA AS [MemberAName], @GenderA AS [MemberAGender], @BirthA AS [MemberABirthDate], @BranchNameA AS [MemberABranchName],
        @MemberBId AS [MemberBId], @NameB AS [MemberBName], @GenderB AS [MemberBGender], @BirthB AS [MemberBBirthDate], @BranchNameB AS [MemberBBranchName],
        CAST(N'unconnected' AS NVARCHAR(30)) AS [RelationshipCategory],
        CAST(NULL AS UNIQUEIDENTIFIER) AS [CommonAncestorId], CAST(NULL AS NVARCHAR(200)) AS [CommonAncestorName],
        CAST(NULL AS INT) AS [DepthFromAncestorToA], CAST(NULL AS INT) AS [DepthFromAncestorToB], CAST(NULL AS INT) AS [TotalGenerationDistance],
        @NameA AS [PathFromAncestorToA], @NameB AS [PathFromAncestorToB],
        CAST(N'Chưa tìm thấy tổ tiên chung hoặc liên kết hôn nhân trực tiếp giữa hai thành viên.' AS NVARCHAR(300)) AS [SuggestedKinship];
END;
GO

/* =====================================================================
   5. Stored Procedure: reports.usp_SaveAiChatMessage
   Ghi nhận lịch sử hỏi đáp của người dùng với Trợ lý ảo AI vào bảng
   reports.AiChatMessages kèm danh sách ID nguồn tư liệu trích dẫn.
   ===================================================================== */
CREATE OR ALTER PROCEDURE [reports].[usp_SaveAiChatMessage]
    @FamilyId            UNIQUEIDENTIFIER,
    @UserId              UNIQUEIDENTIFIER,
    @QueryType           NVARCHAR(30) = N'semantic_search',
    @Question            NVARCHAR(2000),
    @Answer              NVARCHAR(MAX),
    @ReferencedSourceIds NVARCHAR(MAX) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @QueryType NOT IN (N'semantic_search', N'kinship_explain', N'summarization', N'recommendation', N'general')
        THROW 50741, N'QueryType không hợp lệ.', 1;

    IF @ReferencedSourceIds IS NOT NULL AND ISJSON(@ReferencedSourceIds) <> 1
        THROW 50742, N'ReferencedSourceIds phải là chuỗi JSON hợp lệ hoặc NULL.', 1;

    DECLARE @Inserted TABLE ([Id] UNIQUEIDENTIFIER, [CreatedAt] DATETIME2(0));

    INSERT INTO [reports].[AiChatMessages]
        ([FamilyId], [UserId], [QueryType], [Question], [Answer], [ReferencedSourceIds])
    OUTPUT inserted.[Id], inserted.[CreatedAt] INTO @Inserted
    VALUES
        (@FamilyId, @UserId, @QueryType, @Question, @Answer, @ReferencedSourceIds);

    SELECT [Id] AS [MessageId], [CreatedAt] FROM @Inserted;
END;
GO


/* =====================================================================
   1. SP lấy nội dung gốc của Tư liệu / Bài viết và cập nhật Tóm tắt AI
   ===================================================================== */
CREATE OR ALTER PROCEDURE [heritage].[usp_GetKnowledgeSourceContent]
    @FamilyId   UNIQUEIDENTIFIER,
    @SourceType NVARCHAR(30),
    @SourceId   UNIQUEIDENTIFIER
AS
BEGIN
    SET NOCOUNT ON;

    IF @SourceType = N'heritage'
    BEGIN
        SELECT
            i.[Id] AS SourceId,
            i.[FamilyId],
            N'heritage' AS SourceType,
            i.[Title],
            CONCAT_WS(N'. ', NULLIF(i.[Description], N''), NULLIF(i.[Content], N'')) AS Content
        FROM [heritage].[Items] i
        WHERE i.[Id] = @SourceId AND i.[FamilyId] = @FamilyId;
    END
    ELSE IF @SourceType = N'post'
    BEGIN
        SELECT
            p.[Id] AS SourceId,
            p.[FamilyId],
            N'post' AS SourceType,
            N'Bài viết cộng đồng' AS Title,
            p.[Content] AS Content
        FROM [community].[Posts] p
        WHERE p.[Id] = @SourceId AND p.[FamilyId] = @FamilyId;
    END
    ELSE
    BEGIN
        THROW 51422, N'Loại nguồn tư liệu không hợp lệ (chỉ hỗ trợ heritage hoặc post).', 1;
    END
END;
GO

CREATE OR ALTER PROCEDURE [heritage].[usp_UpdateKnowledgeSummary]
    @FamilyId    UNIQUEIDENTIFIER,
    @SourceType  NVARCHAR(30),
    @SourceId    UNIQUEIDENTIFIER,
    @SummaryText NVARCHAR(1000)
AS
BEGIN
    SET NOCOUNT ON;

    UPDATE [heritage].[KnowledgeChunks]
    SET [SummaryText] = @SummaryText,
        [UpdatedAt]   = SYSUTCDATETIME()
    WHERE [FamilyId]   = @FamilyId
      AND [SourceType] = @SourceType
      AND [SourceId]   = @SourceId;

    SELECT @@ROWCOUNT AS UpdatedChunkCount;
END;
GO

/* =====================================================================
   2. SP Đề xuất thành viên liên quan (Kết hợp MemberClosure, Chi họ,
      Nghề nghiệp & Học vấn ngay dưới SQL Server)
   ===================================================================== */
CREATE OR ALTER PROCEDURE [genealogy].[usp_RecommendRelatedMembers]
    @FamilyId       UNIQUEIDENTIFIER,
    @AnchorMemberId UNIQUEIDENTIFIER = NULL,
    @TopK           INT = 4
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @BranchId    UNIQUEIDENTIFIER = NULL;
    DECLARE @Location    NVARCHAR(300)    = NULL;
    DECLARE @BranchName  NVARCHAR(200)    = NULL;
    DECLARE @Occupation  NVARCHAR(200)    = NULL;
    DECLARE @Institution NVARCHAR(200)    = NULL;

    IF @AnchorMemberId IS NOT NULL
    BEGIN
        SELECT
            @BranchId   = m.[BranchId],
            @Location   = m.[Location],
            @BranchName = b.[Name],
            @Occupation = (
                SELECT TOP 1 w.[Position]
                FROM [genealogy].[WorkHistories] w
                WHERE w.[MemberId] = m.[Id]
                ORDER BY w.[StartDate] DESC, w.[Id]
            ),
            @Institution = (
                SELECT TOP 1 e.[Institution]
                FROM [genealogy].[Educations] e
                WHERE e.[MemberId] = m.[Id]
                ORDER BY e.[StartDate] DESC, e.[Id]
            )
        FROM [genealogy].[Members] m
        LEFT JOIN [core].[Branches] b ON b.[Id] = m.[BranchId]
        WHERE m.[Id] = @AnchorMemberId AND m.[FamilyId] = @FamilyId;

        IF @BranchId IS NULL AND @Location IS NULL AND NOT EXISTS (
            SELECT 1 FROM [genealogy].[Members]
            WHERE [Id] = @AnchorMemberId AND [FamilyId] = @FamilyId
        )
        BEGIN
            THROW 51404, N'Không tìm thấy hồ sơ thành viên trong gia đình này.', 1;
        END
    END

    DECLARE @SynthesizedQuery NVARCHAR(500) = CONCAT_WS(
        N' ',
        NULLIF(@BranchName, N''),
        NULLIF(@Occupation, N''),
        NULLIF(@Institution, N''),
        NULLIF(@Location, N'')
    );

    IF LEN(LTRIM(RTRIM(@SynthesizedQuery))) = 0
        SET @SynthesizedQuery = N'Truyền thống lịch sử, nghề nghiệp và sự kiện dòng họ';

    ;WITH KinshipDistance AS (
        SELECT
            other_m.[Id] AS RelatedMemberId,
            MIN(mc1.[Depth] + mc2.[Depth]) AS GenerationDistance
        FROM [genealogy].[MemberClosure] mc1
        INNER JOIN [genealogy].[MemberClosure] mc2
            ON mc1.[AncestorId] = mc2.[AncestorId]
        INNER JOIN [genealogy].[Members] other_m
            ON other_m.[Id] = mc2.[DescendantId]
        WHERE @AnchorMemberId IS NOT NULL
          AND mc1.[DescendantId] = @AnchorMemberId
          AND mc2.[DescendantId] <> @AnchorMemberId
          AND other_m.[FamilyId] = @FamilyId
        GROUP BY other_m.[Id]
    )
    SELECT TOP (@TopK)
        m.[Id]          AS MemberId,
        m.[FullName],
        m.[BirthDate],
        m.[Location],
        b.[Name]        AS BranchName,
        w.[Position]    AS LatestPosition,
        w.[Company]     AS LatestCompany,
        e.[Institution] AS LatestInstitution,
        kd.[GenerationDistance],
        @SynthesizedQuery AS SynthesizedQuery,
        CASE
            WHEN kd.[GenerationDistance] IS NOT NULL AND kd.[GenerationDistance] <= 2
                THEN CONCAT(N'Quan hệ huyết thống gần (cách ', kd.[GenerationDistance], N' đời trên cây gia phả)')
            WHEN @BranchId IS NOT NULL AND m.[BranchId] = @BranchId AND @Location IS NOT NULL AND m.[Location] = @Location
                THEN N'Cùng chi họ và cùng khu vực sinh sống'
            WHEN @BranchId IS NOT NULL AND m.[BranchId] = @BranchId
                THEN CONCAT(N'Cùng thuộc ', b.[Name])
            WHEN @Location IS NOT NULL AND m.[Location] = @Location
                THEN CONCAT(N'Cùng khu vực sinh sống (', m.[Location], N')')
            ELSE N'Thành viên tiêu biểu trong dòng họ'
        END AS MatchReason
    FROM [genealogy].[Members] m
    LEFT JOIN [core].[Branches] b ON b.[Id] = m.[BranchId]
    LEFT JOIN KinshipDistance kd ON kd.[RelatedMemberId] = m.[Id]
    OUTER APPLY (
        SELECT TOP 1 [Position], [Company]
        FROM [genealogy].[WorkHistories]
        WHERE [MemberId] = m.[Id]
        ORDER BY [StartDate] DESC, [Id]
    ) w
    OUTER APPLY (
        SELECT TOP 1 [Institution]
        FROM [genealogy].[Educations]
        WHERE [MemberId] = m.[Id]
        ORDER BY [StartDate] DESC, [Id]
    ) e
    WHERE m.[FamilyId] = @FamilyId
      AND (@AnchorMemberId IS NULL OR m.[Id] <> @AnchorMemberId)
    ORDER BY
        CASE WHEN kd.[GenerationDistance] IS NOT NULL THEN kd.[GenerationDistance] ELSE 999 END ASC,
        CASE WHEN @BranchId IS NOT NULL AND m.[BranchId] = @BranchId THEN 0 ELSE 1 END ASC,
        CASE WHEN @Location IS NOT NULL AND m.[Location] = @Location THEN 0 ELSE 1 END ASC,
        m.[BirthDate] ASC;
END;
GO