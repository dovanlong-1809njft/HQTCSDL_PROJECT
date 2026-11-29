USE [$(DB_NAME)];
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* =====================================================================
   1. Function: heritage.fn_CosineSimilarity
   Tính độ tương đồng Cosine giữa 2 mảng Vector lưu ở dạng chuỗi JSON
   (ví dụ: '[0.12, -0.34, 0.56]') bằng hàm chuẩn OPENJSON.
   Giá trị trả về nằm trong khoảng [-1.0, 1.0] (1.0 là giống hệt nhau).
   ===================================================================== */
CREATE OR ALTER FUNCTION [heritage].[fn_CosineSimilarity]
(
    @VecAJson NVARCHAR(MAX),
    @VecBJson NVARCHAR(MAX)
)
RETURNS FLOAT
AS
BEGIN
    IF @VecAJson IS NULL OR @VecBJson IS NULL
       OR ISJSON(@VecAJson) <> 1 OR ISJSON(@VecBJson) <> 1
    BEGIN
        RETURN NULL;
    END;

    DECLARE @Similarity FLOAT;

    SELECT @Similarity =
        SUM(TRY_CAST(a.[value] AS FLOAT) * TRY_CAST(b.[value] AS FLOAT))
        / NULLIF(
            SQRT(SUM(POWER(TRY_CAST(a.[value] AS FLOAT), 2)))
            * SQRT(SUM(POWER(TRY_CAST(b.[value] AS FLOAT), 2))),
            0.0
          )
    FROM OPENJSON(@VecAJson) AS a
    INNER JOIN OPENJSON(@VecBJson) AS b
        ON a.[key] = b.[key];

    RETURN @Similarity;
END;
GO

/* =====================================================================
   2. Function: genealogy.fn_ResolveVietnameseKinship (5 biến đầu vào)
      & genealogy.fn_SuggestVietnameseKinship (2 biến tương thích ngược)
   Phân rã chính xác cách xưng hô tiếng Việt bằng thuật toán 5 biến:
     - @DepthA, @DepthB: Số đời từ Tổ tiên chung gần nhất (LCA) xuống A và B
     - @GenderA, @GenderB: Giới tính của A và B ('male', 'female', 'other', NULL)
     - @ParentAGender: Giới tính nút cha/mẹ trên đường nối về LCA ('male' = Nội, 'female' = Ngoại)
     - @IsBBranchSenior: 1 nếu nhánh B (hoặc B) vai trên (sinh trước), 0 nếu vai dưới, NULL nếu chưa rõ
   ===================================================================== */
CREATE OR ALTER FUNCTION [genealogy].[fn_ResolveVietnameseKinship]
(
    @DepthA          INT,
    @DepthB          INT,
    @GenderA         NVARCHAR(10) = NULL,
    @GenderB         NVARCHAR(10) = NULL,
    @ParentAGender   NVARCHAR(10) = NULL,
    @IsBBranchSenior BIT          = NULL
)
RETURNS NVARCHAR(500)
AS
BEGIN
    IF @DepthA IS NULL OR @DepthB IS NULL OR @DepthA < 0 OR @DepthB < 0
        RETURN N'Chưa xác định được khoảng cách thế hệ';

    IF @DepthA = 0 AND @DepthB = 0
        RETURN N'Cùng một người (chính bản thân)';

    DECLARE @SideWord NVARCHAR(20) = CASE
        WHEN @ParentAGender = N'male'   THEN N' nội'
        WHEN @ParentAGender = N'female' THEN N' ngoại'
        ELSE N''
    END;

    -- =================================================================
    -- 1. QUAN HỆ TRỰC HỆ: B là bề trên của A (@DepthB = 0, @DepthA > 0)
    -- =================================================================
    IF @DepthB = 0
    BEGIN
        IF @DepthA = 1
        BEGIN
            RETURN CASE
                WHEN @GenderB = N'male'   THEN N'Trực hệ (Cha — Con) | A gọi B (Hô): Bố / Cha (Thầy) | A tự xưng: Con | Chiều ngược lại: B gọi A là Con, tự xưng Bố / Cha'
                WHEN @GenderB = N'female' THEN N'Trực hệ (Mẹ — Con) | A gọi B (Hô): Mẹ (U / Má) | A tự xưng: Con | Chiều ngược lại: B gọi A là Con, tự xưng Mẹ'
                ELSE N'Trực hệ (Bố/Mẹ — Con) | A gọi B (Hô): Bố / Mẹ (Thầy / U) | A tự xưng: Con | Chiều ngược lại: B gọi A là Con, tự xưng Bố / Mẹ'
            END;
        END;

        IF @DepthA = 2
        BEGIN
            RETURN CASE
                WHEN @GenderB = N'male'   THEN CONCAT(N'Trực hệ (Ông', @SideWord, N' — Cháu) | A gọi B (Hô): Ông', @SideWord, N' | A tự xưng: Cháu / Con | Chiều ngược lại: B gọi A là Cháu', @SideWord, N', tự xưng Ông')
                WHEN @GenderB = N'female' THEN CONCAT(N'Trực hệ (Bà', @SideWord, N' — Cháu) | A gọi B (Hô): Bà', @SideWord, N' | A tự xưng: Cháu / Con | Chiều ngược lại: B gọi A là Cháu', @SideWord, N', tự xưng Bà')
                ELSE CONCAT(N'Trực hệ (Ông/Bà', @SideWord, N' — Cháu) | A gọi B (Hô): Ông / Bà', @SideWord, N' | A tự xưng: Cháu / Con')
            END;
        END;

        IF @DepthA = 3
        BEGIN
            RETURN CASE
                WHEN @GenderB = N'male'   THEN CONCAT(N'Trực hệ (Cụ ông', @SideWord, N' — Chắt) | A gọi B (Hô): Cụ ông', @SideWord, N' | A tự xưng: Chắt / Cháu | Chiều ngược lại: B gọi A là Chắt, tự xưng Cụ')
                WHEN @GenderB = N'female' THEN CONCAT(N'Trực hệ (Cụ bà', @SideWord, N' — Chắt) | A gọi B (Hô): Cụ bà', @SideWord, N' | A tự xưng: Chắt / Cháu | Chiều ngược lại: B gọi A là Chắt, tự xưng Cụ')
                ELSE CONCAT(N'Trực hệ (Cụ', @SideWord, N' — Chắt) | A gọi B (Hô): Cụ', @SideWord, N' | A tự xưng: Chắt / Cháu')
            END;
        END;

        IF @DepthA = 4
        BEGIN
            RETURN CASE
                WHEN @GenderB = N'male'   THEN N'Trực hệ (Kỵ ông — Chút) | A gọi B (Hô): Kỵ ông | A tự xưng: Chút / Chắt | Chiều ngược lại: B gọi A là Chút, tự xưng Kỵ'
                WHEN @GenderB = N'female' THEN N'Trực hệ (Kỵ bà — Chút) | A gọi B (Hô): Kỵ bà | A tự xưng: Chút / Chắt | Chiều ngược lại: B gọi A là Chút, tự xưng Kỵ'
                ELSE N'Trực hệ (Kỵ — Chút) | A gọi B (Hô): Kỵ | A tự xưng: Chút / Chắt'
            END;
        END;

        RETURN CONCAT(N'Trực hệ (Tổ tiên đời thứ ', @DepthA + 1, N') | A gọi B (Hô): Cụ / Kỵ | A tự xưng: Chắt / Chút');
    END;

    -- =================================================================
    -- 1B. QUAN HỆ TRỰC HỆ: A là bề trên của B (@DepthA = 0, @DepthB > 0)
    -- =================================================================
    IF @DepthA = 0
    BEGIN
        DECLARE @ChildLabel NVARCHAR(30) = CASE
            WHEN @GenderB = N'male'   THEN N'Con (Con trai)'
            WHEN @GenderB = N'female' THEN N'Con (Con gái)'
            ELSE N'Con'
        END;
        DECLARE @ParentSelf NVARCHAR(30) = CASE
            WHEN @GenderA = N'male'   THEN N'Bố / Cha'
            WHEN @GenderA = N'female' THEN N'Mẹ'
            ELSE N'Bố / Mẹ'
        END;

        IF @DepthB = 1
            RETURN CONCAT(N'Trực hệ (', @ParentSelf, N' — ', @ChildLabel, N') | A gọi B (Hô): ', @ChildLabel, N' | A tự xưng: ', @ParentSelf, N' | Chiều ngược lại: B gọi A là ', @ParentSelf, N', tự xưng Con');

        IF @DepthB = 2
        BEGIN
            DECLARE @GrandSelf NVARCHAR(30) = CASE
                WHEN @GenderA = N'male'   THEN CONCAT(N'Ông', @SideWord)
                WHEN @GenderA = N'female' THEN CONCAT(N'Bà', @SideWord)
                ELSE CONCAT(N'Ông / Bà', @SideWord)
            END;
            RETURN CONCAT(N'Trực hệ (', @GrandSelf, N' — Cháu', @SideWord, N') | A gọi B (Hô): Cháu (Cháu', @SideWord, N') | A tự xưng: ', @GrandSelf, N' | Chiều ngược lại: B gọi A là ', @GrandSelf, N', tự xưng Cháu');
        END;

        IF @DepthB = 3
        BEGIN
            DECLARE @GreatSelf NVARCHAR(30) = CASE
                WHEN @GenderA = N'male'   THEN CONCAT(N'Cụ ông', @SideWord)
                WHEN @GenderA = N'female' THEN CONCAT(N'Cụ bà', @SideWord)
                ELSE N'Cụ'
            END;
            RETURN CONCAT(N'Trực hệ (', @GreatSelf, N' — Chắt) | A gọi B (Hô): Chắt | A tự xưng: Cụ | Chiều ngược lại: B gọi A là ', @GreatSelf, N', tự xưng Chắt / Cháu');
        END;

        IF @DepthB = 4
            RETURN N'Trực hệ (Kỵ — Chút) | A gọi B (Hô): Chút | A tự xưng: Kỵ | Chiều ngược lại: B gọi A là Kỵ, tự xưng Chút / Chắt';

        RETURN CONCAT(N'Trực hệ (Cách ', @DepthB, N' đời) | A gọi B (Hô): Chắt / Chút | A tự xưng: Cụ / Kỵ');
    END;

    -- =================================================================
    -- 2. QUAN HỆ BÀNG HỆ LỆCH 1 ĐỜI (DepthA=2, DepthB=1 hoặc DepthA=3, DepthB=2)
    --    8 tổ hợp: (Nội/Ngoại) x (Lớn/Nhỏ hơn Bố/Mẹ) x (Nam/Nữ)
    -- =================================================================
    IF (@DepthA = 2 AND @DepthB = 1) OR (@DepthA = 3 AND @DepthB = 2)
    BEGIN
        DECLARE @IsCousinUncle BIT = CASE WHEN @DepthA = 3 THEN 1 ELSE 0 END;
        DECLARE @HoSuffix NVARCHAR(10) = CASE WHEN @IsCousinUncle = 1 THEN N' họ' ELSE N'' END;
        DECLARE @UncleTitle NVARCHAR(100) = NULL;
        DECLARE @SpouseHint NVARCHAR(100) = N'';

        IF @ParentAGender = N'male' -- Bên Nội
        BEGIN
            IF @IsBBranchSenior = 1
            BEGIN
                IF @GenderB = N'male'   SELECT @UncleTitle = CONCAT(N'Bác (Bác trai', @HoSuffix, N')'), @SpouseHint = N' (Vợ của Bác gọi là Bác gái)';
                ELSE IF @GenderB = N'female' SELECT @UncleTitle = CONCAT(N'Bác (Bác gái', @HoSuffix, N')'), @SpouseHint = N' (Chồng của Bác gọi là Bác trai)';
                ELSE SELECT @UncleTitle = CONCAT(N'Bác', @HoSuffix);
            END
            ELSE IF @IsBBranchSenior = 0
            BEGIN
                IF @GenderB = N'male'   SELECT @UncleTitle = CONCAT(N'Chú', @HoSuffix), @SpouseHint = N' (Vợ của Chú gọi là Thím)';
                ELSE IF @GenderB = N'female' SELECT @UncleTitle = CONCAT(N'Cô', @HoSuffix), @SpouseHint = N' (Chồng của Cô gọi là Chú hoặc Dượng)';
                ELSE SELECT @UncleTitle = CONCAT(N'Chú / Cô', @HoSuffix);
            END
            ELSE
            BEGIN
                IF @GenderB = N'male'   SELECT @UncleTitle = CONCAT(N'Bác / Chú', @HoSuffix);
                ELSE IF @GenderB = N'female' SELECT @UncleTitle = CONCAT(N'Bác / Cô', @HoSuffix);
                ELSE SELECT @UncleTitle = CONCAT(N'Bác / Chú / Cô', @HoSuffix);
            END;
        END
        ELSE IF @ParentAGender = N'female' -- Bên Ngoại
        BEGIN
            IF @GenderB = N'male'
                SELECT @UncleTitle = CONCAT(N'Cậu', @HoSuffix), @SpouseHint = N' (Vợ của Cậu gọi là Mợ)';
            ELSE IF @GenderB = N'female'
            BEGIN
                IF @IsBBranchSenior = 1      SELECT @UncleTitle = CONCAT(N'Bác (Bác gái', @HoSuffix, N')'), @SpouseHint = N' (Chồng của Bác gọi là Bác trai)';
                ELSE IF @IsBBranchSenior = 0 SELECT @UncleTitle = CONCAT(N'Dì', @HoSuffix), @SpouseHint = N' (Chồng của Dì gọi là Chú hoặc Dượng)';
                ELSE SELECT @UncleTitle = CONCAT(N'Bác / Dì', @HoSuffix);
            END
            ELSE
                SELECT @UncleTitle = CONCAT(N'Bác / Cậu / Dì', @HoSuffix);
        END
        ELSE -- Chưa rõ Nội / Ngoại
        BEGIN
            IF @GenderB = N'male'   SELECT @UncleTitle = CONCAT(N'Bác / Chú / Cậu', @HoSuffix);
            ELSE IF @GenderB = N'female' SELECT @UncleTitle = CONCAT(N'Bác / Cô / Dì', @HoSuffix);
            ELSE SELECT @UncleTitle = CONCAT(N'Bác / Chú / Cô / Cậu / Dì', @HoSuffix);
        END;

        RETURN CONCAT(
            N'Bàng hệ (', @UncleTitle, N' — Cháu) | A gọi B (Hô): ', @UncleTitle,
            N' | A tự xưng: Cháu', @SpouseHint,
            N' | Chiều ngược lại: B gọi A là Cháu, tự xưng ', @UncleTitle
        );
    END;

    -- Chiều ngược lại: A là Bác/Chú/Cô/Cậu/Dì của B (DepthA=1, DepthB=2 hoặc DepthA=2, DepthB=3)
    IF (@DepthA = 1 AND @DepthB = 2) OR (@DepthA = 2 AND @DepthB = 3)
    BEGIN
        -- Khi hoán đổi vai: @ParentAGender truyền vào là giới tính cha/mẹ của B,
        -- và @IsBBranchSenior = 1 nghĩa là nhánh B lớn hơn nhánh A (tức A nhỏ hơn cha/mẹ B)
        DECLARE @AIsSeniorToParentB BIT = CASE
            WHEN @IsBBranchSenior = 1 THEN 0
            WHEN @IsBBranchSenior = 0 THEN 1
            ELSE NULL
        END;
        DECLARE @HoSuffixRev NVARCHAR(10) = CASE WHEN @DepthB = 3 THEN N' họ' ELSE N'' END;
        DECLARE @ASelfTitle NVARCHAR(100) = NULL;

        IF @ParentAGender = N'male' -- A thuộc bên Nội của B
        BEGIN
            IF @AIsSeniorToParentB = 1
                SET @ASelfTitle = CASE
                    WHEN @GenderA = N'male'   THEN CONCAT(N'Bác (Bác trai', @HoSuffixRev, N')')
                    WHEN @GenderA = N'female' THEN CONCAT(N'Bác (Bác gái', @HoSuffixRev, N')')
                    ELSE CONCAT(N'Bác', @HoSuffixRev)
                END;
            ELSE IF @AIsSeniorToParentB = 0
                SET @ASelfTitle = CASE
                    WHEN @GenderA = N'male'   THEN CONCAT(N'Chú', @HoSuffixRev)
                    WHEN @GenderA = N'female' THEN CONCAT(N'Cô', @HoSuffixRev)
                    ELSE CONCAT(N'Chú / Cô', @HoSuffixRev)
                END;
            ELSE
                SET @ASelfTitle = CASE
                    WHEN @GenderA = N'male'   THEN CONCAT(N'Bác / Chú', @HoSuffixRev)
                    WHEN @GenderA = N'female' THEN CONCAT(N'Bác / Cô', @HoSuffixRev)
                    ELSE CONCAT(N'Bác / Chú / Cô', @HoSuffixRev)
                END;
        END
        ELSE IF @ParentAGender = N'female' -- A thuộc bên Ngoại của B
        BEGIN
            IF @GenderA = N'male'
                SET @ASelfTitle = CONCAT(N'Cậu', @HoSuffixRev);
            ELSE IF @GenderA = N'female'
                SET @ASelfTitle = CASE
                    WHEN @AIsSeniorToParentB = 1 THEN CONCAT(N'Bác (Bác gái', @HoSuffixRev, N')')
                    WHEN @AIsSeniorToParentB = 0 THEN CONCAT(N'Dì', @HoSuffixRev)
                    ELSE CONCAT(N'Bác / Dì', @HoSuffixRev)
                END;
            ELSE
                SET @ASelfTitle = CONCAT(N'Bác / Cậu / Dì', @HoSuffixRev);
        END
        ELSE
        BEGIN
            SET @ASelfTitle = CASE
                WHEN @GenderA = N'male'   THEN CONCAT(N'Bác / Chú / Cậu', @HoSuffixRev)
                WHEN @GenderA = N'female' THEN CONCAT(N'Bác / Cô / Dì', @HoSuffixRev)
                ELSE CONCAT(N'Bác / Chú / Cô / Cậu / Dì', @HoSuffixRev)
            END;
        END;

        RETURN CONCAT(
            N'Bàng hệ (', @ASelfTitle, N' — Cháu) | A gọi B (Hô): Cháu | A tự xưng: ', @ASelfTitle,
            N' | Chiều ngược lại: B gọi A là ', @ASelfTitle, N', tự xưng Cháu'
        );
    END;

    -- Bàng hệ cách 2 đời (DepthA=3, DepthB=1 — Anh/chị/em của Ông/Bà)
    IF @DepthA = 3 AND @DepthB = 1
    BEGIN
        DECLARE @GrandUncleTitle NVARCHAR(80) = CASE
            WHEN @GenderB = N'male' THEN
                CASE
                    WHEN @ParentAGender = N'female' THEN N'Ông cậu'
                    WHEN @IsBBranchSenior = 1       THEN N'Ông bác'
                    WHEN @IsBBranchSenior = 0       THEN N'Ông chú'
                    ELSE N'Ông bác / Ông chú / Ông cậu'
                END
            WHEN @GenderB = N'female' THEN
                CASE
                    WHEN @IsBBranchSenior = 1       THEN N'Bà bác'
                    WHEN @ParentAGender = N'female' AND @IsBBranchSenior = 0 THEN N'Bà dì'
                    WHEN @ParentAGender = N'male'   AND @IsBBranchSenior = 0 THEN N'Bà cô'
                    ELSE N'Bà bác / Bà cô / Bà dì'
                END
            ELSE N'Ông / Bà (bác / chú / cô / cậu / dì)'
        END;
        RETURN CONCAT(N'Bàng hệ cách 2 đời (', @GrandUncleTitle, N' — Cháu) | A gọi B (Hô): ', @GrandUncleTitle, N' | A tự xưng: Cháu | Chiều ngược lại: B gọi A là Cháu, tự xưng Ông / Bà');
    END;

    IF @DepthA = 1 AND @DepthB = 3
    BEGIN
        DECLARE @GrandSelfRev NVARCHAR(80) = CASE
            WHEN @GenderA = N'male'   THEN N'Ông (Ông bác / Ông chú / Ông cậu)'
            WHEN @GenderA = N'female' THEN N'Bà (Bà bác / Bà cô / Bà dì)'
            ELSE N'Ông / Bà'
        END;
        RETURN CONCAT(N'Bàng hệ cách 2 đời | A gọi B (Hô): Cháu | A tự xưng: ', @GrandSelfRev, N' | Chiều ngược lại: B gọi A là ', @GrandSelfRev, N', tự xưng Cháu');
    END;

    -- =================================================================
    -- 3. QUAN HỆ NGANG HÀNG: Anh / Chị / Em ruột (Depth=1) và họ (Depth>=2)
    -- =================================================================
    IF @DepthA = @DepthB
    BEGIN
        DECLARE @SibKind NVARCHAR(20) = CASE WHEN @DepthA = 1 THEN N'ruột' ELSE N'họ' END;
        DECLARE @ASelfJunior NVARCHAR(20) = CASE
            WHEN @GenderA = N'male'   THEN N'Anh'
            WHEN @GenderA = N'female' THEN N'Chị'
            ELSE N'Anh / Chị'
        END;
        DECLARE @BSeniorCall NVARCHAR(30) = CASE
            WHEN @GenderB = N'male'   THEN CONCAT(N'Anh (Anh ', @SibKind, N')')
            WHEN @GenderB = N'female' THEN CONCAT(N'Chị (Chị ', @SibKind, N')')
            ELSE CONCAT(N'Anh / Chị (', @SibKind, N')')
        END;
        DECLARE @BJuniorCall NVARCHAR(30) = CASE
            WHEN @GenderB = N'male'   THEN CONCAT(N'Em (Em trai ', @SibKind, N')')
            WHEN @GenderB = N'female' THEN CONCAT(N'Em (Em gái ', @SibKind, N')')
            ELSE CONCAT(N'Em (', @SibKind, N')')
        END;

        IF @IsBBranchSenior = 1 -- B là vai trên
            RETURN CONCAT(
                N'Ngang hàng (', @BSeniorCall, N') | A gọi B (Hô): ', @BSeniorCall,
                N' | A tự xưng: Em | Chiều ngược lại: B gọi A là Em, tự xưng ',
                CASE WHEN @GenderB = N'male' THEN N'Anh' WHEN @GenderB = N'female' THEN N'Chị' ELSE N'Anh / Chị' END
            );

        IF @IsBBranchSenior = 0 -- B là vai dưới
            RETURN CONCAT(
                N'Ngang hàng (', @BJuniorCall, N') | A gọi B (Hô): ', @BJuniorCall,
                N' | A tự xưng: ', @ASelfJunior,
                N' | Chiều ngược lại: B gọi A là ', @ASelfJunior, N', tự xưng Em'
            );

        RETURN CONCAT(
            N'Ngang hàng (Anh chị em ', @SibKind, N') | A gọi B (Hô): Anh / Chị / Em (kèm Cả, Hai, Ba... Út)',
            N' | A tự xưng: Em / Anh / Chị'
        );
    END;

    RETURN CONCAT(
        N'Họ hàng bàng hệ: A cách tổ tiên chung ', @DepthA,
        N' đời, B cách tổ tiên chung ', @DepthB, N' đời'
    );
END;
GO

CREATE OR ALTER FUNCTION [genealogy].[fn_SuggestVietnameseKinship]
(
    @DepthA INT,
    @DepthB INT
)
RETURNS NVARCHAR(300)
AS
BEGIN
    RETURN LEFT([genealogy].[fn_ResolveVietnameseKinship](@DepthA, @DepthB, NULL, NULL, NULL, NULL), 300);
END;
GO

/* =====================================================================
   3. View: heritage.vw_PendingKnowledgeSources
   Liệt kê các Bài viết (community.Posts) và Tư liệu di sản (heritage.Items)
   có nội dung văn bản nhưng chưa được cắt đoạn/nhúng Vector hoặc đang ở
   trạng thái 'pending' / 'failed' cần Pipeline AI đồng bộ.
   ===================================================================== */
CREATE OR ALTER VIEW [heritage].[vw_PendingKnowledgeSources]
AS
    -- Nguồn 1: Bài viết cộng đồng (community.Posts) của Thành viên 3
    SELECT
        p.[FamilyId]                                     AS [FamilyId],
        CAST(N'post' AS NVARCHAR(20))                    AS [SourceType],
        p.[Id]                                           AS [SourceId],
        CONCAT(N'Bài viết cộng đồng #', LEFT(CONVERT(NVARCHAR(36), p.[Id]), 8)) AS [Title],
        p.[Content]                                      AS [RawContent],
        COALESCE(kc.[CurrentStatus], N'unindexed')       AS [SyncStatus],
        CAST(p.[CreatedAt] AS DATETIME2(0))              AS [CreatedAt]
    FROM [community].[Posts] AS p
    OUTER APPLY (
        SELECT TOP (1) c.[SyncStatus] AS [CurrentStatus]
        FROM [heritage].[KnowledgeChunks] AS c
        WHERE c.[SourceType] = N'post'
          AND c.[SourceId] = p.[Id]
        ORDER BY
            CASE WHEN c.[SyncStatus] IN (N'pending', N'failed') THEN 0 ELSE 1 END,
            c.[ChunkIndex] ASC
    ) AS kc
    WHERE LEN(LTRIM(RTRIM(ISNULL(p.[Content], N'')))) > 0
      AND (kc.[CurrentStatus] IS NULL OR kc.[CurrentStatus] IN (N'pending', N'failed'))

    UNION ALL

    -- Nguồn 2: Tư liệu di sản (heritage.Items) của Thành viên 4
    SELECT
        i.[FamilyId]                                     AS [FamilyId],
        CAST(N'heritage' AS NVARCHAR(20))                AS [SourceType],
        i.[Id]                                           AS [SourceId],
        i.[Title]                                        AS [Title],
        CONCAT(
            i.[Title], N'. ',
            ISNULL(NULLIF(LTRIM(RTRIM(i.[Description])), N'') + N'. ', N''),
            ISNULL(LTRIM(RTRIM(i.[Content])), N'')
        )                                                AS [RawContent],
        COALESCE(kc.[CurrentStatus], N'unindexed')       AS [SyncStatus],
        CAST(i.[CreatedAt] AS DATETIME2(0))              AS [CreatedAt]
    FROM [heritage].[Items] AS i
    OUTER APPLY (
        SELECT TOP (1) c.[SyncStatus] AS [CurrentStatus]
        FROM [heritage].[KnowledgeChunks] AS c
        WHERE c.[SourceType] = N'heritage'
          AND c.[SourceId] = i.[Id]
        ORDER BY
            CASE WHEN c.[SyncStatus] IN (N'pending', N'failed') THEN 0 ELSE 1 END,
            c.[ChunkIndex] ASC
    ) AS kc
    WHERE (
            LEN(LTRIM(RTRIM(ISNULL(i.[Content], N'')))) > 0
            OR LEN(LTRIM(RTRIM(ISNULL(i.[Description], N'')))) > 0
          )
      AND (kc.[CurrentStatus] IS NULL OR kc.[CurrentStatus] IN (N'pending', N'failed'));
GO
