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

/* =====================================================================
   4. Stored Procedure: genealogy.usp_FindRelationshipPath
   Truy vấn bảng bao đóng genealogy.MemberClosure (của Thành viên 2) kết hợp
   bảng genealogy.Marriages và genealogy.ParentChild để tìm:
     - Tổ tiên chung gần nhất (Lowest Common Ancestor - LCA)
     - Số bậc thế hệ từ LCA tới Thành viên A (DepthA) và Thành viên B (DepthB)
     - Đường đi phả hệ chi tiết từ tổ tiên chung tới từng thành viên
     - Gợi ý danh xưng / quan hệ họ hàng Việt Nam chuẩn xác.
   ===================================================================== */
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
        @BirthA      DATE,
        @BirthB      DATE,
        @GenderA     NVARCHAR(10),
        @GenderB     NVARCHAR(10),
        @BranchNameA NVARCHAR(200),
        @BranchNameB NVARCHAR(200);

    SELECT
        @FamilyA     = m.[FamilyId],
        @NameA       = m.[FullName],
        @BirthA      = m.[BirthDate],
        @GenderA     = m.[Gender],
        @BranchNameA = b.[Name]
    FROM [genealogy].[Members] AS m
    LEFT JOIN [core].[Branches] AS b ON b.[Id] = m.[BranchId]
    WHERE m.[Id] = @MemberAId;

    SELECT
        @FamilyB     = m.[FamilyId],
        @NameB       = m.[FullName],
        @BirthB      = m.[BirthDate],
        @GenderB     = m.[Gender],
        @BranchNameB = b.[Name]
    FROM [genealogy].[Members] AS m
    LEFT JOIN [core].[Branches] AS b ON b.[Id] = m.[BranchId]
    WHERE m.[Id] = @MemberBId;

    IF @NameA IS NULL OR @NameB IS NULL
        THROW 50732, N'Một hoặc cả hai thành viên không tồn tại trong gia phả.', 1;

    -- Đảm bảo bảng bao đóng genealogy.MemberClosure đã được đồng bộ đầy đủ
    -- cho dòng họ này (phòng trường hợp dữ liệu được chèn trực tiếp từ 01_seed.sql)
    IF EXISTS (
        SELECT 1
        FROM [genealogy].[Members] AS m
        WHERE m.[FamilyId] IN (@FamilyA, @FamilyB)
          AND NOT EXISTS (
              SELECT 1
              FROM [genealogy].[MemberClosure] AS mc
              WHERE mc.[AncestorId] = m.[Id] AND mc.[DescendantId] = m.[Id]
          )
    )
    OR EXISTS (
        SELECT 1
        FROM [genealogy].[ParentChild] AS pc
        INNER JOIN [genealogy].[Members] AS m ON m.[Id] = pc.[ParentId]
        WHERE m.[FamilyId] IN (@FamilyA, @FamilyB)
          AND NOT EXISTS (
              SELECT 1
              FROM [genealogy].[MemberClosure] AS mc
              WHERE mc.[AncestorId] = pc.[ParentId] AND mc.[DescendantId] = pc.[ChildId]
          )
    )
    BEGIN
        ;WITH ClosureTree AS
        (
            SELECT
                m.[Id] AS [AncestorId],
                m.[Id] AS [DescendantId],
                0      AS [Depth]
            FROM [genealogy].[Members] AS m
            WHERE m.[FamilyId] IN (@FamilyA, @FamilyB)

            UNION ALL

            SELECT
                ct.[AncestorId],
                pc.[ChildId] AS [DescendantId],
                ct.[Depth] + 1 AS [Depth]
            FROM ClosureTree AS ct
            INNER JOIN [genealogy].[ParentChild] AS pc
                ON pc.[ParentId] = ct.[DescendantId]
            WHERE ct.[Depth] < 30
        ),
        MinClosure AS
        (
            SELECT
                [AncestorId],
                [DescendantId],
                MIN([Depth]) AS [Depth]
            FROM ClosureTree
            GROUP BY [AncestorId], [DescendantId]
        )
        MERGE INTO [genealogy].[MemberClosure] AS target
        USING MinClosure AS source
        ON  target.[AncestorId]   = source.[AncestorId]
        AND target.[DescendantId] = source.[DescendantId]
        WHEN MATCHED AND source.[Depth] < target.[Depth] THEN
            UPDATE SET target.[Depth] = source.[Depth]
        WHEN NOT MATCHED THEN
            INSERT ([AncestorId], [DescendantId], [Depth])
            VALUES (source.[AncestorId], source.[DescendantId], source.[Depth]);
    END;

    -- Trường hợp 1: Hai ID là cùng một người
    IF @MemberAId = @MemberBId
    BEGIN
        SELECT
            @MemberAId                                          AS [MemberAId],
            @NameA                                              AS [MemberAName],
            @BirthA                                             AS [MemberABirthDate],
            @GenderA                                            AS [MemberAGender],
            @BranchNameA                                        AS [MemberABranchName],
            @MemberBId                                          AS [MemberBId],
            @NameB                                              AS [MemberBName],
            @BirthB                                             AS [MemberBBirthDate],
            @GenderB                                            AS [MemberBGender],
            @BranchNameB                                        AS [MemberBBranchName],
            CAST(N'self' AS NVARCHAR(30))                       AS [RelationshipCategory],
            @MemberAId                                          AS [CommonAncestorId],
            @NameA                                              AS [CommonAncestorName],
            0                                                   AS [DepthFromAncestorToA],
            0                                                   AS [DepthFromAncestorToB],
            0                                                   AS [TotalGenerationDistance],
            CAST(N'direct' AS NVARCHAR(20))                     AS [LineageSide],
            CAST(NULL AS BIT)                                   AS [IsBBranchSenior],
            @NameA                                              AS [PathFromAncestorToA],
            @NameB                                              AS [PathFromAncestorToB],
            [genealogy].[fn_ResolveVietnameseKinship](0, 0, @GenderA, @GenderB, NULL, NULL) AS [SuggestedKinship];
        RETURN;
    END;

    -- Trường hợp 2: Quan hệ Vợ - Chồng trực tiếp trong bảng genealogy.Marriages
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
        DECLARE @MarriageKinship NVARCHAR(400);
        SET @MarriageKinship = CONCAT(
            N'Quan hệ Hôn nhân trực tiếp: ',
            CASE
                WHEN @GenderA = N'male' AND @GenderB = N'female'
                    THEN N'A là Chồng, B là Vợ (A gọi B: Vợ / Em — tự xưng: Chồng / Anh; B gọi A: Chồng / Anh — tự xưng: Vợ / Em)'
                WHEN @GenderA = N'female' AND @GenderB = N'male'
                    THEN N'A là Vợ, B là Chồng (A gọi B: Chồng / Anh — tự xưng: Vợ / Em; B gọi A: Vợ / Em — tự xưng: Chồng / Anh)'
                ELSE N'Vợ — Chồng (gọi Vợ/Chồng hoặc Anh/Em)'
            END,
            CASE WHEN @MarriedDate IS NOT NULL
                 THEN CONCAT(N' — Kết hôn ngày ', CONVERT(NVARCHAR(10), @MarriedDate, 120))
                 ELSE N''
            END
        );

        SELECT
            @MemberAId                                          AS [MemberAId],
            @NameA                                              AS [MemberAName],
            @BirthA                                             AS [MemberABirthDate],
            @GenderA                                            AS [MemberAGender],
            @BranchNameA                                        AS [MemberABranchName],
            @MemberBId                                          AS [MemberBId],
            @NameB                                              AS [MemberBName],
            @BirthB                                             AS [MemberBBirthDate],
            @GenderB                                            AS [MemberBGender],
            @BranchNameB                                        AS [MemberBBranchName],
            CAST(N'marriage' AS NVARCHAR(30))                   AS [RelationshipCategory],
            CAST(NULL AS UNIQUEIDENTIFIER)                      AS [CommonAncestorId],
            CAST(NULL AS NVARCHAR(200))                         AS [CommonAncestorName],
            0                                                   AS [DepthFromAncestorToA],
            0                                                   AS [DepthFromAncestorToB],
            0                                                   AS [TotalGenerationDistance],
            CAST(N'marriage' AS NVARCHAR(20))                   AS [LineageSide],
            CAST(NULL AS BIT)                                   AS [IsBBranchSenior],
            CONCAT(@NameA, N' <==> ', @NameB)                   AS [PathFromAncestorToA],
            CONCAT(@NameB, N' <==> ', @NameA)                   AS [PathFromAncestorToB],
            @MarriageKinship                                    AS [SuggestedKinship];
        RETURN;
    END;

    -- Trường hợp 3: Quan hệ huyết thống trực hệ hoặc bàng hệ qua bảng bao đóng MemberClosure
    DECLARE
        @CommonAncestorId   UNIQUEIDENTIFIER = NULL,
        @CommonAncestorName NVARCHAR(200)    = NULL,
        @DepthA             INT              = NULL,
        @DepthB             INT              = NULL;

    SELECT TOP (1)
        @CommonAncestorId   = ca.[AncestorId],
        @CommonAncestorName = anc.[FullName],
        @DepthA             = ca.[Depth],
        @DepthB             = cb.[Depth]
    FROM [genealogy].[MemberClosure] AS ca
    INNER JOIN [genealogy].[MemberClosure] AS cb
        ON cb.[AncestorId] = ca.[AncestorId]
    INNER JOIN [genealogy].[Members] AS anc
        ON anc.[Id] = ca.[AncestorId]
    WHERE ca.[DescendantId] = @MemberAId
      AND cb.[DescendantId] = @MemberBId
    ORDER BY
        (ca.[Depth] + cb.[Depth]) ASC,
        CASE WHEN anc.[Gender] = N'male' THEN 0 ELSE 1 END ASC,
        ca.[Depth] ASC,
        anc.[BirthDate] ASC;

    IF @CommonAncestorId IS NOT NULL
    BEGIN
        DECLARE @PathToA NVARCHAR(1000) = @CommonAncestorName;
        DECLARE @PathToB NVARCHAR(1000) = @CommonAncestorName;
        DECLARE @ParentAGender NVARCHAR(10) = NULL;
        DECLARE @IsBBranchSenior BIT = NULL;
        DECLARE @LineageSide NVARCHAR(20) = N'direct';

        -- Xác định ParentAGender (nút cha/mẹ của thành viên vai dưới trên đường nối tới LCA)
        -- Nếu DepthA >= 2: lấy cha/mẹ của A trên đường tới LCA (cUp.Depth = DepthA - 1, cDown.Depth = 1)
        -- Nếu DepthA IN (0, 1) và DepthB >= 2: lấy cha/mẹ của B trên đường tới LCA (cUp.Depth = DepthB - 1, cDown.Depth = 1)
        IF @DepthA >= 2
        BEGIN
            SELECT TOP (1) @ParentAGender = m.[Gender]
            FROM [genealogy].[MemberClosure] AS cUp
            INNER JOIN [genealogy].[MemberClosure] AS cDown
                ON cDown.[AncestorId] = cUp.[DescendantId]
            INNER JOIN [genealogy].[Members] AS m
                ON m.[Id] = cUp.[DescendantId]
            WHERE cUp.[AncestorId] = @CommonAncestorId
              AND cDown.[DescendantId] = @MemberAId
              AND cUp.[Depth] = (@DepthA - 1)
              AND cDown.[Depth] = 1
            ORDER BY CASE WHEN m.[Gender] = N'male' THEN 0 ELSE 1 END ASC;
        END
        ELSE IF @DepthB >= 2
        BEGIN
            SELECT TOP (1) @ParentAGender = m.[Gender]
            FROM [genealogy].[MemberClosure] AS cUp
            INNER JOIN [genealogy].[MemberClosure] AS cDown
                ON cDown.[AncestorId] = cUp.[DescendantId]
            INNER JOIN [genealogy].[Members] AS m
                ON m.[Id] = cUp.[DescendantId]
            WHERE cUp.[AncestorId] = @CommonAncestorId
              AND cDown.[DescendantId] = @MemberBId
              AND cUp.[Depth] = (@DepthB - 1)
              AND cDown.[Depth] = 1
            ORDER BY CASE WHEN m.[Gender] = N'male' THEN 0 ELSE 1 END ASC;
        END;

        SET @LineageSide = CASE
            WHEN @ParentAGender = N'male'   THEN N'paternal'
            WHEN @ParentAGender = N'female' THEN N'maternal'
            WHEN @DepthA = 0 OR @DepthB = 0 THEN N'direct'
            ELSE N'unknown'
        END;

        -- Xác định Seniority (IsBBranchSenior):
        -- So sánh BirthDate tại nhánh phân tách đầu tiên ở Depth = 1 dưới LCA (SplitA vs SplitB).
        -- Với anh chị em ruột (DepthA = 1, DepthB = 1), SplitA chính là A và SplitB chính là B.
        -- Với anh chị em họ (2,2) hoặc bác/chú/cô/cậu/dì (2,1), SplitA và SplitB là hai anh chị em ruột đời trên dưới LCA.
        IF @DepthA >= 1 AND @DepthB >= 1
        BEGIN
            DECLARE @SplitABirth DATE = NULL, @SplitBBirth DATE = NULL;

            SELECT TOP (1) @SplitABirth = m.[BirthDate]
            FROM [genealogy].[MemberClosure] AS cUp
            INNER JOIN [genealogy].[MemberClosure] AS cDown
                ON cDown.[AncestorId] = cUp.[DescendantId]
            INNER JOIN [genealogy].[Members] AS m
                ON m.[Id] = cUp.[DescendantId]
            WHERE cUp.[AncestorId] = @CommonAncestorId
              AND cDown.[DescendantId] = @MemberAId
              AND cUp.[Depth] = 1
              AND cDown.[Depth] = (@DepthA - 1);

            SELECT TOP (1) @SplitBBirth = m.[BirthDate]
            FROM [genealogy].[MemberClosure] AS cUp
            INNER JOIN [genealogy].[MemberClosure] AS cDown
                ON cDown.[AncestorId] = cUp.[DescendantId]
            INNER JOIN [genealogy].[Members] AS m
                ON m.[Id] = cUp.[DescendantId]
            WHERE cUp.[AncestorId] = @CommonAncestorId
              AND cDown.[DescendantId] = @MemberBId
              AND cUp.[Depth] = 1
              AND cDown.[Depth] = (@DepthB - 1);

            IF @SplitABirth IS NOT NULL AND @SplitBBirth IS NOT NULL AND @SplitABirth <> @SplitBBirth
                SET @IsBBranchSenior = CASE WHEN @SplitBBirth < @SplitABirth THEN 1 ELSE 0 END;
            ELSE IF @DepthA = @DepthB AND @BirthA IS NOT NULL AND @BirthB IS NOT NULL AND @BirthA <> @BirthB
                SET @IsBBranchSenior = CASE WHEN @BirthB < @BirthA THEN 1 ELSE 0 END;
        END;

        -- Dựng chuỗi đường đi từ Tổ tiên chung xuống A dựa trên MemberClosure
        SELECT @PathToA = STRING_AGG(m.[FullName], N' -> ') WITHIN GROUP (ORDER BY cUp.[Depth] ASC)
        FROM [genealogy].[MemberClosure] AS cUp
        INNER JOIN [genealogy].[MemberClosure] AS cDown
            ON cDown.[AncestorId] = cUp.[DescendantId]
        INNER JOIN [genealogy].[Members] AS m
            ON m.[Id] = cUp.[DescendantId]
        WHERE cUp.[AncestorId] = @CommonAncestorId
          AND cDown.[DescendantId] = @MemberAId
          AND (cUp.[Depth] + cDown.[Depth]) = @DepthA;

        -- Dựng chuỗi đường đi từ Tổ tiên chung xuống B dựa trên MemberClosure
        SELECT @PathToB = STRING_AGG(m.[FullName], N' -> ') WITHIN GROUP (ORDER BY cUp.[Depth] ASC)
        FROM [genealogy].[MemberClosure] AS cUp
        INNER JOIN [genealogy].[MemberClosure] AS cDown
            ON cDown.[AncestorId] = cUp.[DescendantId]
        INNER JOIN [genealogy].[Members] AS m
            ON m.[Id] = cUp.[DescendantId]
        WHERE cUp.[AncestorId] = @CommonAncestorId
          AND cDown.[DescendantId] = @MemberBId
          AND (cUp.[Depth] + cDown.[Depth]) = @DepthB;

        SELECT
            @MemberAId                                          AS [MemberAId],
            @NameA                                              AS [MemberAName],
            @BirthA                                             AS [MemberABirthDate],
            @GenderA                                            AS [MemberAGender],
            @BranchNameA                                        AS [MemberABranchName],
            @MemberBId                                          AS [MemberBId],
            @NameB                                              AS [MemberBName],
            @BirthB                                             AS [MemberBBirthDate],
            @GenderB                                            AS [MemberBGender],
            @BranchNameB                                        AS [MemberBBranchName],
            CASE
                WHEN @DepthA = 0 OR @DepthB = 0 THEN CAST(N'direct_lineage' AS NVARCHAR(30))
                ELSE CAST(N'collateral_bloodline' AS NVARCHAR(30))
            END                                                 AS [RelationshipCategory],
            @CommonAncestorId                                   AS [CommonAncestorId],
            @CommonAncestorName                                 AS [CommonAncestorName],
            @DepthA                                             AS [DepthFromAncestorToA],
            @DepthB                                             AS [DepthFromAncestorToB],
            (@DepthA + @DepthB)                                 AS [TotalGenerationDistance],
            @LineageSide                                        AS [LineageSide],
            @IsBBranchSenior                                    AS [IsBBranchSenior],
            ISNULL(@PathToA, @NameA)                            AS [PathFromAncestorToA],
            ISNULL(@PathToB, @NameB)                            AS [PathFromAncestorToB],
            [genealogy].[fn_ResolveVietnameseKinship](@DepthA, @DepthB, @GenderA, @GenderB, @ParentAGender, @IsBBranchSenior) AS [SuggestedKinship];
        RETURN;
    END;

    -- Trường hợp 4: Quan hệ Thông gia / Dâu / Rể (một người là vợ/chồng của người có huyết thống với người kia)
    DECLARE
        @SpouseId           UNIQUEIDENTIFIER = NULL,
        @SpouseName         NVARCHAR(200)    = NULL,
        @SpouseGender       NVARCHAR(10)     = NULL,
        @SpouseBirth        DATE             = NULL,
        @SpouseSide         NVARCHAR(10)     = NULL,
        @AffinalAncestorId  UNIQUEIDENTIFIER = NULL,
        @AffinalAncestor    NVARCHAR(200)    = NULL,
        @AffinalDepthA      INT              = NULL,
        @AffinalDepthB      INT              = NULL;

    -- Kiểm tra nếu B là vợ/chồng của một người S có huyết thống với A
    SELECT TOP (1)
        @SpouseId          = s.[Id],
        @SpouseName        = s.[FullName],
        @SpouseGender      = s.[Gender],
        @SpouseBirth       = s.[BirthDate],
        @SpouseSide        = N'B',
        @AffinalAncestorId = ca.[AncestorId],
        @AffinalAncestor   = anc.[FullName],
        @AffinalDepthA     = ca.[Depth],
        @AffinalDepthB     = cs.[Depth]
    FROM [genealogy].[Marriages] AS mr
    INNER JOIN [genealogy].[Members] AS s
        ON s.[Id] = CASE WHEN mr.[Spouse1Id] = @MemberBId THEN mr.[Spouse2Id] ELSE mr.[Spouse1Id] END
    INNER JOIN [genealogy].[MemberClosure] AS ca
        ON ca.[DescendantId] = @MemberAId
    INNER JOIN [genealogy].[MemberClosure] AS cs
        ON cs.[AncestorId] = ca.[AncestorId] AND cs.[DescendantId] = s.[Id]
    INNER JOIN [genealogy].[Members] AS anc
        ON anc.[Id] = ca.[AncestorId]
    WHERE mr.[Spouse1Id] = @MemberBId OR mr.[Spouse2Id] = @MemberBId
    ORDER BY (ca.[Depth] + cs.[Depth]) ASC, CASE WHEN anc.[Gender] = N'male' THEN 0 ELSE 1 END ASC;

    -- Nếu chưa thấy, kiểm tra nếu A là vợ/chồng của một người S có huyết thống với B
    IF @SpouseId IS NULL
    BEGIN
        SELECT TOP (1)
            @SpouseId          = s.[Id],
            @SpouseName        = s.[FullName],
            @SpouseGender      = s.[Gender],
            @SpouseBirth       = s.[BirthDate],
            @SpouseSide        = N'A',
            @AffinalAncestorId = cb.[AncestorId],
            @AffinalAncestor   = anc.[FullName],
            @AffinalDepthA     = cs.[Depth],
            @AffinalDepthB     = cb.[Depth]
        FROM [genealogy].[Marriages] AS mr
        INNER JOIN [genealogy].[Members] AS s
            ON s.[Id] = CASE WHEN mr.[Spouse1Id] = @MemberAId THEN mr.[Spouse2Id] ELSE mr.[Spouse1Id] END
        INNER JOIN [genealogy].[MemberClosure] AS cb
            ON cb.[DescendantId] = @MemberBId
        INNER JOIN [genealogy].[MemberClosure] AS cs
            ON cs.[AncestorId] = cb.[AncestorId] AND cs.[DescendantId] = s.[Id]
        INNER JOIN [genealogy].[Members] AS anc
            ON anc.[Id] = cb.[AncestorId]
        WHERE mr.[Spouse1Id] = @MemberAId OR mr.[Spouse2Id] = @MemberAId
        ORDER BY (cs.[Depth] + cb.[Depth]) ASC, CASE WHEN anc.[Gender] = N'male' THEN 0 ELSE 1 END ASC;
    END;

    IF @SpouseId IS NOT NULL
    BEGIN
        DECLARE
            @BloodAId              UNIQUEIDENTIFIER = CASE WHEN @SpouseSide = N'A' THEN @SpouseId ELSE @MemberAId END,
            @BloodBId              UNIQUEIDENTIFIER = CASE WHEN @SpouseSide = N'B' THEN @SpouseId ELSE @MemberBId END,
            @BloodAGender          NVARCHAR(10)     = CASE WHEN @SpouseSide = N'A' THEN @SpouseGender ELSE @GenderA END,
            @BloodBGender          NVARCHAR(10)     = CASE WHEN @SpouseSide = N'B' THEN @SpouseGender ELSE @GenderB END,
            @AffinalParentGender   NVARCHAR(10)     = NULL,
            @AffinalIsBSenior      BIT              = NULL,
            @AffinalLineageSide    NVARCHAR(20)     = N'affinal',
            @AffinalKinship        NVARCHAR(400)    = NULL;

        IF @AffinalDepthA >= 2
        BEGIN
            SELECT TOP (1) @AffinalParentGender = m.[Gender]
            FROM [genealogy].[MemberClosure] AS cUp
            INNER JOIN [genealogy].[MemberClosure] AS cDown ON cDown.[AncestorId] = cUp.[DescendantId]
            INNER JOIN [genealogy].[Members] AS m ON m.[Id] = cUp.[DescendantId]
            WHERE cUp.[AncestorId] = @AffinalAncestorId
              AND cDown.[DescendantId] = @BloodAId
              AND cUp.[Depth] = (@AffinalDepthA - 1)
              AND cDown.[Depth] = 1
            ORDER BY CASE WHEN m.[Gender] = N'male' THEN 0 ELSE 1 END ASC;
        END
        ELSE IF @AffinalDepthB >= 2
        BEGIN
            SELECT TOP (1) @AffinalParentGender = m.[Gender]
            FROM [genealogy].[MemberClosure] AS cUp
            INNER JOIN [genealogy].[MemberClosure] AS cDown ON cDown.[AncestorId] = cUp.[DescendantId]
            INNER JOIN [genealogy].[Members] AS m ON m.[Id] = cUp.[DescendantId]
            WHERE cUp.[AncestorId] = @AffinalAncestorId
              AND cDown.[DescendantId] = @BloodBId
              AND cUp.[Depth] = (@AffinalDepthB - 1)
              AND cDown.[Depth] = 1
            ORDER BY CASE WHEN m.[Gender] = N'male' THEN 0 ELSE 1 END ASC;
        END;

        SET @AffinalLineageSide = CASE
            WHEN @AffinalParentGender = N'male'   THEN N'paternal'
            WHEN @AffinalParentGender = N'female' THEN N'maternal'
            ELSE N'affinal'
        END;

        IF @AffinalDepthA >= 1 AND @AffinalDepthB >= 1
        BEGIN
            DECLARE @AffSplitABirth DATE = NULL, @AffSplitBBirth DATE = NULL;
            SELECT TOP (1) @AffSplitABirth = m.[BirthDate]
            FROM [genealogy].[MemberClosure] AS cUp
            INNER JOIN [genealogy].[MemberClosure] AS cDown ON cDown.[AncestorId] = cUp.[DescendantId]
            INNER JOIN [genealogy].[Members] AS m ON m.[Id] = cUp.[DescendantId]
            WHERE cUp.[AncestorId] = @AffinalAncestorId
              AND cDown.[DescendantId] = @BloodAId
              AND cUp.[Depth] = 1 AND cDown.[Depth] = (@AffinalDepthA - 1);

            SELECT TOP (1) @AffSplitBBirth = m.[BirthDate]
            FROM [genealogy].[MemberClosure] AS cUp
            INNER JOIN [genealogy].[MemberClosure] AS cDown ON cDown.[AncestorId] = cUp.[DescendantId]
            INNER JOIN [genealogy].[Members] AS m ON m.[Id] = cUp.[DescendantId]
            WHERE cUp.[AncestorId] = @AffinalAncestorId
              AND cDown.[DescendantId] = @BloodBId
              AND cUp.[Depth] = 1 AND cDown.[Depth] = (@AffinalDepthB - 1);

            IF @AffSplitABirth IS NOT NULL AND @AffSplitBBirth IS NOT NULL AND @AffSplitABirth <> @AffSplitBBirth
                SET @AffinalIsBSenior = CASE WHEN @AffSplitBBirth < @AffSplitABirth THEN 1 ELSE 0 END;
        END;

        -- Phân giải danh xưng Dâu / Rể chính xác theo bảng quy chuẩn Mục 2, 3, 4
        IF @SpouseSide = N'B'
        BEGIN
            IF @AffinalDepthA = 0 AND @AffinalDepthB = 1
                SET @AffinalKinship = CASE
                    WHEN @GenderB = N'female' THEN CONCAT(N'Quan hệ Hôn nhân (Dâu/Rể): B là Con dâu của A (vợ của ', @SpouseName, N') — A gọi B: Con (Con dâu), tự xưng: ', CASE WHEN @GenderA = N'male' THEN N'Bố' WHEN @GenderA = N'female' THEN N'Mẹ' ELSE N'Bố/Mẹ' END, N'; B gọi A: ', CASE WHEN @GenderA = N'male' THEN N'Bố chồng' WHEN @GenderA = N'female' THEN N'Mẹ chồng' ELSE N'Bố/Mẹ' END, N', tự xưng: Con')
                    WHEN @GenderB = N'male'   THEN CONCAT(N'Quan hệ Hôn nhân (Dâu/Rể): B là Con rể của A (chồng của ', @SpouseName, N') — A gọi B: Con (Con rể), tự xưng: ', CASE WHEN @GenderA = N'male' THEN N'Bố' WHEN @GenderA = N'female' THEN N'Mẹ' ELSE N'Bố/Mẹ' END, N'; B gọi A: ', CASE WHEN @GenderA = N'male' THEN N'Bố vợ' WHEN @GenderA = N'female' THEN N'Mẹ vợ' ELSE N'Bố/Mẹ' END, N', tự xưng: Con')
                    ELSE CONCAT(N'Quan hệ Hôn nhân (Dâu/Rể): B là Con dâu / Con rể của A (phối ngẫu của ', @SpouseName, N')')
                END;
            ELSE IF @AffinalDepthA = 2 AND @AffinalDepthB = 1
                SET @AffinalKinship = CASE
                    WHEN @AffinalParentGender = N'male' AND @AffinalIsBSenior = 1 AND @GenderB = N'female'
                        THEN CONCAT(N'Quan hệ Bàng hệ qua Hôn nhân (Bên Nội): B là Bác gái của A (vợ của Bác ', @SpouseName, N') — A gọi B: Bác (Bác gái), tự xưng: Cháu')
                    WHEN @AffinalParentGender = N'male' AND @AffinalIsBSenior = 1 AND @GenderB = N'male'
                        THEN CONCAT(N'Quan hệ Bàng hệ qua Hôn nhân (Bên Nội): B là Bác trai của A (chồng của Bác ', @SpouseName, N') — A gọi B: Bác (Bác trai), tự xưng: Cháu')
                    WHEN @AffinalParentGender = N'male' AND @AffinalIsBSenior = 0 AND @GenderB = N'female'
                        THEN CONCAT(N'Quan hệ Bàng hệ qua Hôn nhân (Bên Nội): B là Thím của A (vợ của Chú ', @SpouseName, N') — A gọi B: Thím, tự xưng: Cháu')
                    WHEN @AffinalParentGender = N'male' AND @AffinalIsBSenior = 0 AND @GenderB = N'male'
                        THEN CONCAT(N'Quan hệ Bàng hệ qua Hôn nhân (Bên Nội): B là Chú / Dượng của A (chồng của Cô ', @SpouseName, N') — A gọi B: Chú / Dượng, tự xưng: Cháu')
                    WHEN @AffinalParentGender = N'female' AND @SpouseGender = N'male' AND @GenderB = N'female'
                        THEN CONCAT(N'Quan hệ Bàng hệ qua Hôn nhân (Bên Ngoại): B là Mợ của A (vợ của Cậu ', @SpouseName, N') — A gọi B: Mợ, tự xưng: Cháu')
                    WHEN @AffinalParentGender = N'female' AND @SpouseGender = N'female' AND @AffinalIsBSenior = 1 AND @GenderB = N'male'
                        THEN CONCAT(N'Quan hệ Bàng hệ qua Hôn nhân (Bên Ngoại): B là Bác trai của A (chồng của Bác gái ', @SpouseName, N') — A gọi B: Bác (Bác trai), tự xưng: Cháu')
                    WHEN @AffinalParentGender = N'female' AND @SpouseGender = N'female' AND @AffinalIsBSenior = 0 AND @GenderB = N'male'
                        THEN CONCAT(N'Quan hệ Bàng hệ qua Hôn nhân (Bên Ngoại): B là Chú / Dượng của A (chồng của Dì ', @SpouseName, N') — A gọi B: Chú / Dượng, tự xưng: Cháu')
                    ELSE CONCAT(N'Quan hệ Họ hàng qua Hôn nhân (Dâu/Rể): Phối ngẫu của ', @SpouseName, N' — ', [genealogy].[fn_ResolveVietnameseKinship](@AffinalDepthA, @AffinalDepthB, @BloodAGender, @BloodBGender, @AffinalParentGender, @AffinalIsBSenior))
                END;
            ELSE IF (@AffinalDepthA = 1 AND @AffinalDepthB = 1) OR (@AffinalDepthA = 2 AND @AffinalDepthB = 2)
                SET @AffinalKinship = CASE
                    WHEN @AffinalIsBSenior = 1 AND @GenderB = N'female'
                        THEN CONCAT(N'Quan hệ Ngang hàng qua Hôn nhân: B là Chị dâu của A (vợ của Anh ', @SpouseName, N') — A gọi B: Chị dâu, tự xưng: Em')
                    WHEN @AffinalIsBSenior = 1 AND @GenderB = N'male'
                        THEN CONCAT(N'Quan hệ Ngang hàng qua Hôn nhân: B là Anh rể của A (chồng của Chị ', @SpouseName, N') — A gọi B: Anh rể, tự xưng: Em')
                    WHEN @AffinalIsBSenior = 0 AND @GenderB = N'female'
                        THEN CONCAT(N'Quan hệ Ngang hàng qua Hôn nhân: B là Em dâu của A (vợ của Em ', @SpouseName, N') — A gọi B: Em dâu, tự xưng: ', CASE WHEN @GenderA = N'male' THEN N'Anh' WHEN @GenderA = N'female' THEN N'Chị' ELSE N'Anh/Chị' END)
                    WHEN @AffinalIsBSenior = 0 AND @GenderB = N'male'
                        THEN CONCAT(N'Quan hệ Ngang hàng qua Hôn nhân: B là Em rể của A (chồng của Em ', @SpouseName, N') — A gọi B: Em rể, tự xưng: ', CASE WHEN @GenderA = N'male' THEN N'Anh' WHEN @GenderA = N'female' THEN N'Chị' ELSE N'Anh/Chị' END)
                    ELSE CONCAT(N'Quan hệ Ngang hàng qua Hôn nhân: B là Anh/Chị/Em dâu rể của A (phối ngẫu của ', @SpouseName, N')')
                END;
        END
        ELSE IF @SpouseSide = N'A'
        BEGIN
            IF @AffinalDepthA = 1 AND @AffinalDepthB = 0
                SET @AffinalKinship = CASE
                    WHEN @SpouseGender = N'male' AND @GenderB = N'male'
                        THEN CONCAT(N'Quan hệ Hôn nhân (Gia đình chồng): B là Bố chồng của A (cha của ', @SpouseName, N') — A gọi B: Bố (Bố chồng), tự xưng: Con')
                    WHEN @SpouseGender = N'male' AND @GenderB = N'female'
                        THEN CONCAT(N'Quan hệ Hôn nhân (Gia đình chồng): B là Mẹ chồng của A (mẹ của ', @SpouseName, N') — A gọi B: Mẹ (Mẹ chồng), tự xưng: Con')
                    WHEN @SpouseGender = N'female' AND @GenderB = N'male'
                        THEN CONCAT(N'Quan hệ Hôn nhân (Gia đình vợ): B là Bố vợ của A (cha của ', @SpouseName, N') — A gọi B: Bố (Bố vợ), tự xưng: Con')
                    WHEN @SpouseGender = N'female' AND @GenderB = N'female'
                        THEN CONCAT(N'Quan hệ Hôn nhân (Gia đình vợ): B là Mẹ vợ của A (mẹ của ', @SpouseName, N') — A gọi B: Mẹ (Mẹ vợ), tự xưng: Con')
                    ELSE CONCAT(N'Quan hệ Hôn nhân: B là Bố/Mẹ chồng hoặc Bố/Mẹ vợ của A (cha/mẹ của ', @SpouseName, N') — A gọi B: Bố/Mẹ, tự xưng: Con')
                END;
        END;

        IF @AffinalKinship IS NULL
            SET @AffinalKinship = CONCAT(
                N'Quan hệ Họ hàng qua Hôn nhân (Dâu/Rể): Thông qua ', @SpouseName,
                N' — ', [genealogy].[fn_ResolveVietnameseKinship](@AffinalDepthA, @AffinalDepthB, @BloodAGender, @BloodBGender, @AffinalParentGender, @AffinalIsBSenior)
            );

        SELECT
            @MemberAId                                          AS [MemberAId],
            @NameA                                              AS [MemberAName],
            @BirthA                                             AS [MemberABirthDate],
            @GenderA                                            AS [MemberAGender],
            @BranchNameA                                        AS [MemberABranchName],
            @MemberBId                                          AS [MemberBId],
            @NameB                                              AS [MemberBName],
            @BirthB                                             AS [MemberBBirthDate],
            @GenderB                                            AS [MemberBGender],
            @BranchNameB                                        AS [MemberBBranchName],
            CAST(N'affinal_in_law' AS NVARCHAR(30))             AS [RelationshipCategory],
            @AffinalAncestorId                                  AS [CommonAncestorId],
            @AffinalAncestor                                    AS [CommonAncestorName],
            @AffinalDepthA                                      AS [DepthFromAncestorToA],
            @AffinalDepthB                                      AS [DepthFromAncestorToB],
            (@AffinalDepthA + @AffinalDepthB)                   AS [TotalGenerationDistance],
            @AffinalLineageSide                                 AS [LineageSide],
            @AffinalIsBSenior                                   AS [IsBBranchSenior],
            CASE WHEN @SpouseSide = N'A'
                 THEN CONCAT(@AffinalAncestor, N' -> ... -> ', @SpouseName, N' (Vợ/Chồng của ', @NameA, N')')
                 ELSE CONCAT(@AffinalAncestor, N' -> ... -> ', @NameA)
            END                                                 AS [PathFromAncestorToA],
            CASE WHEN @SpouseSide = N'B'
                 THEN CONCAT(@AffinalAncestor, N' -> ... -> ', @SpouseName, N' (Vợ/Chồng của ', @NameB, N')')
                 ELSE CONCAT(@AffinalAncestor, N' -> ... -> ', @NameB)
            END                                                 AS [PathFromAncestorToB],
            @AffinalKinship                                     AS [SuggestedKinship];
        RETURN;
    END;

    -- Trường hợp 5: Chưa tìm thấy đường nối trong cây gia phả
    SELECT
        @MemberAId                                              AS [MemberAId],
        @NameA                                                  AS [MemberAName],
        @BirthA                                                 AS [MemberABirthDate],
        @GenderA                                                AS [MemberAGender],
        @BranchNameA                                            AS [MemberABranchName],
        @MemberBId                                              AS [MemberBId],
        @NameB                                                  AS [MemberBName],
        @BirthB                                                 AS [MemberBBirthDate],
        @GenderB                                                AS [MemberBGender],
        @BranchNameB                                            AS [MemberBBranchName],
        CAST(N'unconnected' AS NVARCHAR(30))                    AS [RelationshipCategory],
        CAST(NULL AS UNIQUEIDENTIFIER)                          AS [CommonAncestorId],
        CAST(NULL AS NVARCHAR(200))                             AS [CommonAncestorName],
        CAST(NULL AS INT)                                       AS [DepthFromAncestorToA],
        CAST(NULL AS INT)                                       AS [DepthFromAncestorToB],
        CAST(NULL AS INT)                                       AS [TotalGenerationDistance],
        CAST(N'unknown' AS NVARCHAR(20))                        AS [LineageSide],
        CAST(NULL AS BIT)                                       AS [IsBBranchSenior],
        @NameA                                                  AS [PathFromAncestorToA],
        @NameB                                                  AS [PathFromAncestorToB],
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