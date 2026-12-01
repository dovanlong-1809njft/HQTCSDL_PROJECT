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
   2B. Function: genealogy.fn_ResolveAffinalKinship
   Phân rã cách gọi (Hô) và tự xưng cho mọi quan hệ qua Hôn nhân:
     - @SpouseSide = 'DIRECT': Vợ - Chồng trực tiếp
     - @SpouseSide = 'B'     : B là vợ/chồng của người huyết thống SB với A
                               (Con dâu/rể, Thím, Mợ, Dượng, Chị dâu, Anh rể...)
     - @SpouseSide = 'A'     : A là vợ/chồng của người huyết thống SA với B
                               (Gọi Bố/Mẹ chồng/vợ, Anh/Chị/Em chồng/vợ, Cháu của chồng/vợ...)
     - @SpouseSide = 'BOTH'  : Cả A và B đều kết hôn vào họ (Chị em dâu / Bạn dâu,
                               Anh em đồng hao / cột chèo, Dâu rể lệch đời...)
   ===================================================================== */
CREATE OR ALTER FUNCTION [genealogy].[fn_ResolveAffinalKinship]
(
    @SpouseSide       NVARCHAR(10),
    @DepthA           INT           = 0,
    @DepthB           INT           = 0,
    @GenderA          NVARCHAR(10)  = NULL,
    @GenderB          NVARCHAR(10)  = NULL,
    @SpouseAGender    NVARCHAR(10)  = NULL,
    @SpouseBGender    NVARCHAR(10)  = NULL,
    @ParentSideGender NVARCHAR(10)  = NULL,
    @IsBBranchSenior  BIT           = NULL,
    @SpouseInfo       NVARCHAR(200) = NULL
)
RETURNS NVARCHAR(500)
AS
BEGIN
    DECLARE @LinkNote NVARCHAR(220) = CASE
        WHEN NULLIF(LTRIM(RTRIM(@SpouseInfo)), N'') IS NOT NULL
        THEN CONCAT(N' (qua ', @SpouseInfo, N')')
        ELSE N''
    END;

    -- -----------------------------------------------------------------
    -- 1. VỢ - CHỒNG TRỰC TIẾP
    -- -----------------------------------------------------------------
    IF @SpouseSide = N'DIRECT'
    BEGIN
        IF @GenderA = N'male' AND @GenderB = N'female'
            RETURN CONCAT(N'Hôn nhân trực tiếp (Chồng — Vợ)', @LinkNote, N' | A gọi B (Hô): Vợ / Em | A tự xưng: Chồng / Anh | Chiều ngược lại: B gọi A là Chồng / Anh, tự xưng Vợ / Em');
        IF @GenderA = N'female' AND @GenderB = N'male'
            RETURN CONCAT(N'Hôn nhân trực tiếp (Vợ — Chồng)', @LinkNote, N' | A gọi B (Hô): Chồng / Anh | A tự xưng: Vợ / Em | Chiều ngược lại: B gọi A là Vợ / Em, tự xưng Chồng / Anh');
        RETURN CONCAT(N'Hôn nhân trực tiếp (Vợ — Chồng)', @LinkNote, N' | A gọi B (Hô): Vợ / Chồng (Em / Anh) | A tự xưng: Chồng / Vợ (Anh / Em)');
    END;

    DECLARE @InLawB NVARCHAR(20) = CASE
        WHEN @GenderB = N'female' THEN N' dâu'
        WHEN @GenderB = N'male'   THEN N' rể'
        ELSE N' dâu/rể'
    END;
    DECLARE @InLawA NVARCHAR(20) = CASE
        WHEN @GenderA = N'female' THEN N' dâu'
        WHEN @GenderA = N'male'   THEN N' rể'
        ELSE N' dâu/rể'
    END;
    DECLARE @SideWord NVARCHAR(20) = CASE
        WHEN @ParentSideGender = N'male'   THEN N' nội'
        WHEN @ParentSideGender = N'female' THEN N' ngoại'
        ELSE N''
    END;

    -- -----------------------------------------------------------------
    -- 2. B LÀ VỢ/CHỒNG CỦA NGƯỜI HUYẾT THỐNG SB VỚI A (@SpouseSide = 'B')
    -- -----------------------------------------------------------------
    IF @SpouseSide = N'B'
    BEGIN
        -- 2.1. A là bề trên trực tiếp của SB -> B là Con dâu/rể, Cháu dâu/rể, Chắt dâu/rể
        IF @DepthA = 0
        BEGIN
            DECLARE @SelfUpperB NVARCHAR(30);
            IF @DepthB = 1
            BEGIN
                SET @SelfUpperB = CASE WHEN @GenderA = N'male' THEN N'Bố / Cha' WHEN @GenderA = N'female' THEN N'Mẹ' ELSE N'Bố / Mẹ' END;
                RETURN CONCAT(N'Hôn nhân (Bố/Mẹ — Con', @InLawB, N')', @LinkNote,
                    N' | A gọi B (Hô): Con (Con', @InLawB, N') | A tự xưng: ', @SelfUpperB,
                    N' | Chiều ngược lại: B gọi A là ', @SelfUpperB,
                    CASE WHEN @SpouseBGender = N'male' THEN N' chồng' WHEN @SpouseBGender = N'female' THEN N' vợ' ELSE N'' END,
                    N', tự xưng Con');
            END;
            IF @DepthB = 2
            BEGIN
                SET @SelfUpperB = CASE WHEN @GenderA = N'male' THEN CONCAT(N'Ông', @SideWord) WHEN @GenderA = N'female' THEN CONCAT(N'Bà', @SideWord) ELSE CONCAT(N'Ông / Bà', @SideWord) END;
                RETURN CONCAT(N'Hôn nhân (Ông/Bà — Cháu', @InLawB, N')', @LinkNote,
                    N' | A gọi B (Hô): Cháu (Cháu', @InLawB, N') | A tự xưng: ', @SelfUpperB,
                    N' | Chiều ngược lại: B gọi A là ', @SelfUpperB, N', tự xưng Cháu');
            END;
            IF @DepthB = 3
                RETURN CONCAT(N'Hôn nhân (Cụ — Chắt', @InLawB, N')', @LinkNote,
                    N' | A gọi B (Hô): Chắt (Chắt', @InLawB, N') | A tự xưng: Cụ | Chiều ngược lại: B gọi A là Cụ, tự xưng Chắt / Cháu');
        END;

        -- 2.2. B là vợ/chồng của Bác / Chú / Cô / Cậu / Dì của A (DepthA=2, DepthB=1 hoặc 3, 2)
        IF (@DepthA = 2 AND @DepthB = 1) OR (@DepthA = 3 AND @DepthB = 2)
        BEGIN
            DECLARE @HoB NVARCHAR(10) = CASE WHEN @DepthA = 3 THEN N' họ' ELSE N'' END;
            DECLARE @TitleSpouseUncle NVARCHAR(60) = N'Bác / Thím / Mợ / Chú / Dượng';

            IF @ParentSideGender = N'male' -- Bên Nội
            BEGIN
                IF @IsBBranchSenior = 1
                    SET @TitleSpouseUncle = CASE WHEN @GenderB = N'female' THEN CONCAT(N'Bác (Bác gái', @HoB, N')') WHEN @GenderB = N'male' THEN CONCAT(N'Bác (Bác trai', @HoB, N')') ELSE CONCAT(N'Bác', @HoB) END;
                ELSE IF @IsBBranchSenior = 0
                    SET @TitleSpouseUncle = CASE
                        WHEN @SpouseBGender = N'male'   OR (@SpouseBGender IS NULL AND @GenderB = N'female') THEN CONCAT(N'Thím', @HoB)
                        WHEN @SpouseBGender = N'female' OR (@SpouseBGender IS NULL AND @GenderB = N'male')   THEN CONCAT(N'Chú / Dượng', @HoB)
                        ELSE CONCAT(N'Thím / Chú / Dượng', @HoB)
                    END;
                ELSE
                    SET @TitleSpouseUncle = CASE WHEN @GenderB = N'female' THEN CONCAT(N'Bác gái / Thím', @HoB) WHEN @GenderB = N'male' THEN CONCAT(N'Bác trai / Chú / Dượng', @HoB) ELSE CONCAT(N'Bác / Thím / Dượng', @HoB) END;
            END
            ELSE IF @ParentSideGender = N'female' -- Bên Ngoại
            BEGIN
                IF @SpouseBGender = N'male'
                    SET @TitleSpouseUncle = CONCAT(N'Mợ', @HoB);
                ELSE IF @SpouseBGender = N'female'
                    SET @TitleSpouseUncle = CASE
                        WHEN @IsBBranchSenior = 1 THEN CONCAT(N'Bác (Bác trai', @HoB, N')')
                        WHEN @IsBBranchSenior = 0 THEN CONCAT(N'Chú / Dượng', @HoB)
                        ELSE CONCAT(N'Bác trai / Chú / Dượng', @HoB)
                    END;
                ELSE
                    SET @TitleSpouseUncle = CASE WHEN @GenderB = N'female' THEN CONCAT(N'Mợ', @HoB) WHEN @GenderB = N'male' THEN CONCAT(N'Bác trai / Chú / Dượng', @HoB) ELSE CONCAT(N'Mợ / Bác / Dượng', @HoB) END;
            END
            ELSE
                SET @TitleSpouseUncle = CASE WHEN @GenderB = N'female' THEN CONCAT(N'Bác gái / Thím / Mợ', @HoB) WHEN @GenderB = N'male' THEN CONCAT(N'Bác trai / Chú / Dượng', @HoB) ELSE CONCAT(N'Bác / Thím / Mợ / Dượng', @HoB) END;

            RETURN CONCAT(N'Hôn nhân bàng hệ (', @TitleSpouseUncle, N' — Cháu)', @LinkNote,
                N' | A gọi B (Hô): ', @TitleSpouseUncle, N' | A tự xưng: Cháu | Chiều ngược lại: B gọi A là Cháu, tự xưng ', @TitleSpouseUncle);
        END;

        -- 2.3. A là Bác/Chú/Cô/Cậu/Dì của SB -> B là Cháu dâu/rể
        IF (@DepthA = 1 AND @DepthB = 2) OR (@DepthA = 2 AND @DepthB = 3)
        BEGIN
            DECLARE @AUpperRev BIT = CASE WHEN @IsBBranchSenior = 1 THEN 0 WHEN @IsBBranchSenior = 0 THEN 1 ELSE NULL END;
            DECLARE @SelfUncleA NVARCHAR(50) = CASE
                WHEN @ParentSideGender = N'male' AND @AUpperRev = 1 THEN N'Bác'
                WHEN @ParentSideGender = N'male' AND @AUpperRev = 0 AND @GenderA = N'male'   THEN N'Chú'
                WHEN @ParentSideGender = N'male' AND @AUpperRev = 0 AND @GenderA = N'female' THEN N'Cô'
                WHEN @ParentSideGender = N'female' AND @GenderA = N'male'   THEN N'Cậu'
                WHEN @ParentSideGender = N'female' AND @GenderA = N'female' AND @AUpperRev = 1 THEN N'Bác'
                WHEN @ParentSideGender = N'female' AND @GenderA = N'female' AND @AUpperRev = 0 THEN N'Dì'
                ELSE N'Bác / Chú / Cô / Cậu / Dì'
            END;
            RETURN CONCAT(N'Hôn nhân bàng hệ (', @SelfUncleA, N' — Cháu', @InLawB, N')', @LinkNote,
                N' | A gọi B (Hô): Cháu (Cháu', @InLawB, N') | A tự xưng: ', @SelfUncleA,
                N' | Chiều ngược lại: B gọi A là ', @SelfUncleA, N', tự xưng Cháu');
        END;

        -- 2.4. Ngang hàng: Chị dâu / Anh rể / Em dâu / Em rể (ruột hoặc họ)
        IF @DepthA = @DepthB AND @DepthA >= 1
        BEGIN
            DECLARE @SibHoB NVARCHAR(10) = CASE WHEN @DepthA = 1 THEN N'' ELSE N' họ' END;
            DECLARE @SelfSeniorA NVARCHAR(20) = CASE WHEN @GenderA = N'male' THEN N'Anh' WHEN @GenderA = N'female' THEN N'Chị' ELSE N'Anh / Chị' END;

            IF @IsBBranchSenior = 1
            BEGIN
                DECLARE @CallElderInLaw NVARCHAR(40) = CASE
                    WHEN @GenderB = N'female' THEN CONCAT(N'Chị dâu', @SibHoB)
                    WHEN @GenderB = N'male'   THEN CONCAT(N'Anh rể', @SibHoB)
                    ELSE CONCAT(N'Anh rể / Chị dâu', @SibHoB)
                END;
                RETURN CONCAT(N'Hôn nhân ngang hàng (', @CallElderInLaw, N')', @LinkNote,
                    N' | A gọi B (Hô): ', @CallElderInLaw, N' | A tự xưng: Em | Chiều ngược lại: B gọi A là Em, tự xưng ',
                    CASE WHEN @GenderB = N'female' THEN N'Chị' WHEN @GenderB = N'male' THEN N'Anh' ELSE N'Anh / Chị' END);
            END;
            IF @IsBBranchSenior = 0
            BEGIN
                DECLARE @CallYoungerInLaw NVARCHAR(40) = CONCAT(N'Em', @InLawB, @SibHoB);
                RETURN CONCAT(N'Hôn nhân ngang hàng (', @CallYoungerInLaw, N')', @LinkNote,
                    N' | A gọi B (Hô): ', @CallYoungerInLaw, N' | A tự xưng: ', @SelfSeniorA,
                    N' | Chiều ngược lại: B gọi A là ', @SelfSeniorA,
                    CASE WHEN @SpouseBGender = N'male' THEN N' chồng' WHEN @SpouseBGender = N'female' THEN N' vợ' ELSE N'' END,
                    N', tự xưng Em');
            END;
            RETURN CONCAT(N'Hôn nhân ngang hàng (Anh rể / Chị dâu / Em dâu / Em rể', @SibHoB, N')', @LinkNote, N' | A gọi B theo thứ bậc của vợ/chồng B');
        END;
    END;

    -- -----------------------------------------------------------------
    -- 3. A LÀ VỢ/CHỒNG CỦA NGƯỜI HUYẾT THỐNG SA VỚI B (@SpouseSide = 'A')
    --    (A gọi người thân bên nhà chồng / nhà vợ)
    -- -----------------------------------------------------------------
    IF @SpouseSide = N'A'
    BEGIN
        DECLARE @FamilySide NVARCHAR(15) = CASE
            WHEN @SpouseAGender = N'male'   THEN N' chồng'
            WHEN @SpouseAGender = N'female' THEN N' vợ'
            ELSE N' chồng/vợ'
        END;

        -- 3.1. B là bề trên trực tiếp của chồng/vợ A (Bố/Mẹ, Ông/Bà, Cụ chồng/vợ)
        IF @DepthB = 0
        BEGIN
            IF @DepthA = 1
            BEGIN
                DECLARE @ParentInLaw NVARCHAR(40) = CASE
                    WHEN @GenderB = N'male'   THEN CONCAT(N'Bố', @FamilySide, N' (Bố / Cha)')
                    WHEN @GenderB = N'female' THEN CONCAT(N'Mẹ', @FamilySide, N' (Mẹ)')
                    ELSE CONCAT(N'Bố / Mẹ', @FamilySide)
                END;
                RETURN CONCAT(N'Hôn nhân (Con', @InLawA, N' — ', @ParentInLaw, N')', @LinkNote,
                    N' | A gọi B (Hô): ', @ParentInLaw, N' | A tự xưng: Con | Chiều ngược lại: B gọi A là Con (Con', @InLawA, N'), tự xưng ',
                    CASE WHEN @GenderB = N'male' THEN N'Bố / Cha' WHEN @GenderB = N'female' THEN N'Mẹ' ELSE N'Bố / Mẹ' END);
            END;
            IF @DepthA = 2
            BEGIN
                DECLARE @GrandInLaw NVARCHAR(40) = CASE
                    WHEN @GenderB = N'male'   THEN CONCAT(N'Ông', @SideWord, @FamilySide)
                    WHEN @GenderB = N'female' THEN CONCAT(N'Bà', @SideWord, @FamilySide)
                    ELSE CONCAT(N'Ông / Bà', @SideWord, @FamilySide)
                END;
                RETURN CONCAT(N'Hôn nhân (Cháu', @InLawA, N' — ', @GrandInLaw, N')', @LinkNote,
                    N' | A gọi B (Hô): ', @GrandInLaw, N' | A tự xưng: Cháu | Chiều ngược lại: B gọi A là Cháu', @InLawA, N', tự xưng ',
                    CASE WHEN @GenderB = N'male' THEN N'Ông' WHEN @GenderB = N'female' THEN N'Bà' ELSE N'Ông / Bà' END);
            END;
            IF @DepthA = 3
                RETURN CONCAT(N'Hôn nhân (Chắt', @InLawA, N' — Cụ', @FamilySide, N')', @LinkNote,
                    N' | A gọi B (Hô): Cụ (', CASE WHEN @GenderB = N'male' THEN N'Cụ ông' WHEN @GenderB = N'female' THEN N'Cụ bà' ELSE N'Cụ' END,
                    N') | A tự xưng: Chắt / Cháu | Chiều ngược lại: B gọi A là Chắt', @InLawA, N', tự xưng Cụ');
        END;

        -- 3.2. B là Bác/Chú/Cô/Cậu/Dì của chồng/vợ A -> A gọi theo chồng/vợ, xưng Cháu
        IF (@DepthA = 2 AND @DepthB = 1) OR (@DepthA = 3 AND @DepthB = 2)
        BEGIN
            DECLARE @HoA1 NVARCHAR(10) = CASE WHEN @DepthA = 3 THEN N' họ' ELSE N'' END;
            DECLARE @TitleBForA NVARCHAR(60) = CASE
                WHEN @ParentSideGender = N'male' AND @IsBBranchSenior = 1 THEN CONCAT(N'Bác', @HoA1)
                WHEN @ParentSideGender = N'male' AND @IsBBranchSenior = 0 AND @GenderB = N'male'   THEN CONCAT(N'Chú', @HoA1)
                WHEN @ParentSideGender = N'male' AND @IsBBranchSenior = 0 AND @GenderB = N'female' THEN CONCAT(N'Cô', @HoA1)
                WHEN @ParentSideGender = N'female' AND @GenderB = N'male'   THEN CONCAT(N'Cậu', @HoA1)
                WHEN @ParentSideGender = N'female' AND @GenderB = N'female' AND @IsBBranchSenior = 1 THEN CONCAT(N'Bác', @HoA1)
                WHEN @ParentSideGender = N'female' AND @GenderB = N'female' AND @IsBBranchSenior = 0 THEN CONCAT(N'Dì', @HoA1)
                ELSE CONCAT(N'Bác / Chú / Cô / Cậu / Dì', @HoA1)
            END;
            RETURN CONCAT(N'Hôn nhân bàng hệ (', @TitleBForA, @FamilySide, N' — Cháu', @InLawA, N')', @LinkNote,
                N' | A gọi B (Hô): ', @TitleBForA, N' | A tự xưng: Cháu | Chiều ngược lại: B gọi A là Cháu', @InLawA, N', tự xưng ', @TitleBForA);
        END;

        -- 3.3. B là Cháu của chồng/vợ A -> A tự xưng đúng vai dâu/rể (Thím, Mợ, Bác gái/trai, Chú/Dượng)
        IF (@DepthA = 1 AND @DepthB = 2) OR (@DepthA = 2 AND @DepthB = 3)
        BEGIN
            DECLARE @HoA2 NVARCHAR(10) = CASE WHEN @DepthB = 3 THEN N' họ' ELSE N'' END;
            DECLARE @SAIsSenior BIT = CASE WHEN @IsBBranchSenior = 1 THEN 0 WHEN @IsBBranchSenior = 0 THEN 1 ELSE NULL END;
            DECLARE @ASpouseRole NVARCHAR(60) = N'Bác / Thím / Mợ / Chú / Dượng';

            IF @ParentSideGender = N'male' -- Chồng/vợ A thuộc bên Nội của B
            BEGIN
                IF @SAIsSenior = 1
                    SET @ASpouseRole = CASE WHEN @GenderA = N'female' THEN CONCAT(N'Bác gái', @HoA2) WHEN @GenderA = N'male' THEN CONCAT(N'Bác trai', @HoA2) ELSE CONCAT(N'Bác', @HoA2) END;
                ELSE IF @SAIsSenior = 0
                    SET @ASpouseRole = CASE
                        WHEN @SpouseAGender = N'male'   OR (@SpouseAGender IS NULL AND @GenderA = N'female') THEN CONCAT(N'Thím', @HoA2)
                        WHEN @SpouseAGender = N'female' OR (@SpouseAGender IS NULL AND @GenderA = N'male')   THEN CONCAT(N'Chú / Dượng', @HoA2)
                        ELSE CONCAT(N'Thím / Chú / Dượng', @HoA2)
                    END;
            END
            ELSE IF @ParentSideGender = N'female' -- Chồng/vợ A thuộc bên Ngoại của B
            BEGIN
                IF @SpouseAGender = N'male'
                    SET @ASpouseRole = CONCAT(N'Mợ', @HoA2);
                ELSE IF @SpouseAGender = N'female'
                    SET @ASpouseRole = CASE WHEN @SAIsSenior = 1 THEN CONCAT(N'Bác trai', @HoA2) WHEN @SAIsSenior = 0 THEN CONCAT(N'Chú / Dượng', @HoA2) ELSE CONCAT(N'Bác trai / Dượng', @HoA2) END;
            END;

            RETURN CONCAT(N'Hôn nhân bàng hệ (', @ASpouseRole, N' — Cháu)', @LinkNote,
                N' | A gọi B (Hô): Cháu | A tự xưng: ', @ASpouseRole,
                N' | Chiều ngược lại: B gọi A là ', @ASpouseRole, N', tự xưng Cháu');
        END;

        -- 3.4. Ngang hàng: A gọi Anh/Chị/Em nhà chồng hoặc nhà vợ
        IF @DepthA = @DepthB AND @DepthA >= 1
        BEGIN
            DECLARE @SibHoA NVARCHAR(10) = CASE WHEN @DepthA = 1 THEN N'' ELSE N' họ' END;
            IF @IsBBranchSenior = 1
            BEGIN
                DECLARE @ElderSideB NVARCHAR(40) = CASE
                    WHEN @GenderB = N'male'   THEN CONCAT(N'Anh', @FamilySide, @SibHoA)
                    WHEN @GenderB = N'female' THEN CONCAT(N'Chị', @FamilySide, @SibHoA)
                    ELSE CONCAT(N'Anh / Chị', @FamilySide, @SibHoA)
                END;
                RETURN CONCAT(N'Hôn nhân ngang hàng (', @ElderSideB, N' — Em', @InLawA, N')', @LinkNote,
                    N' | A gọi B (Hô): ', @ElderSideB, N' | A tự xưng: Em | Chiều ngược lại: B gọi A là Em', @InLawA, N', tự xưng ',
                    CASE WHEN @GenderB = N'male' THEN N'Anh' WHEN @GenderB = N'female' THEN N'Chị' ELSE N'Anh / Chị' END);
            END;
            IF @IsBBranchSenior = 0
            BEGIN
                DECLARE @YoungerSideB NVARCHAR(40) = CONCAT(N'Em', @FamilySide, @SibHoA);
                DECLARE @ASelfElder NVARCHAR(30) = CASE WHEN @GenderA = N'female' THEN N'Chị (Chị dâu)' WHEN @GenderA = N'male' THEN N'Anh (Anh rể)' ELSE N'Anh / Chị' END;
                RETURN CONCAT(N'Hôn nhân ngang hàng (', @ASelfElder, N' — ', @YoungerSideB, N')', @LinkNote,
                    N' | A gọi B (Hô): ', @YoungerSideB, N' | A tự xưng: ', @ASelfElder,
                    N' | Chiều ngược lại: B gọi A là ', @ASelfElder, N', tự xưng Em');
            END;
        END;
    END;

    -- -----------------------------------------------------------------
    -- 4. CẢ A VÀ B ĐỀU KẾT HÔN VÀO HỌ (@SpouseSide = 'BOTH')
    --    (Chị em dâu / Bạn dâu, Anh em đồng hao / cột chèo, Dâu rể lệch đời)
    -- -----------------------------------------------------------------
    IF @SpouseSide = N'BOTH'
    BEGIN
        IF @DepthA = @DepthB AND @DepthA >= 1
        BEGIN
            DECLARE @PairKind NVARCHAR(60) = CASE
                WHEN @GenderA = N'female' AND @GenderB = N'female' THEN N'Chị em dâu (Bạn dâu)'
                WHEN @GenderA = N'male'   AND @GenderB = N'male'   THEN N'Anh em đồng hao (Cột chèo)'
                ELSE N'Anh chị em dâu — rể trong họ'
            END;
            IF @IsBBranchSenior = 1
                RETURN CONCAT(N'Hôn nhân hai phía: ', @PairKind, @LinkNote,
                    N' | A gọi B (Hô): ', CASE WHEN @GenderB = N'male' THEN N'Anh (Anh rể)' WHEN @GenderB = N'female' THEN N'Chị (Chị dâu)' ELSE N'Anh / Chị' END,
                    N' | A tự xưng: Em | Chiều ngược lại: B gọi A là Em', @InLawA, N', tự xưng ',
                    CASE WHEN @GenderB = N'male' THEN N'Anh' WHEN @GenderB = N'female' THEN N'Chị' ELSE N'Anh / Chị' END);
            IF @IsBBranchSenior = 0
                RETURN CONCAT(N'Hôn nhân hai phía: ', @PairKind, @LinkNote,
                    N' | A gọi B (Hô): Em (Em', @InLawB, N') | A tự xưng: ',
                    CASE WHEN @GenderA = N'male' THEN N'Anh' WHEN @GenderA = N'female' THEN N'Chị' ELSE N'Anh / Chị' END,
                    N' | Chiều ngược lại: B gọi A là ',
                    CASE WHEN @GenderA = N'male' THEN N'Anh (Anh rể)' WHEN @GenderA = N'female' THEN N'Chị (Chị dâu)' ELSE N'Anh / Chị' END,
                    N', tự xưng Em');
            RETURN CONCAT(N'Hôn nhân hai phía: ', @PairKind, @LinkNote, N' | Xưng hô Anh / Chị / Em theo vai vế của vợ/chồng hai bên');
        END;

        -- Lệch đời (ví dụ vợ của cháu gọi vợ của chú là Thím, gọi chồng của cô là Chú/Dượng...)
        IF (@DepthA = 2 AND @DepthB = 1) OR (@DepthA = 3 AND @DepthB = 2)
            RETURN [genealogy].[fn_ResolveAffinalKinship](N'B', @DepthA, @DepthB, @GenderA, @GenderB, @SpouseAGender, @SpouseBGender, @ParentSideGender, @IsBBranchSenior, @SpouseInfo);

        IF (@DepthA = 1 AND @DepthB = 2) OR (@DepthA = 2 AND @DepthB = 3)
            RETURN [genealogy].[fn_ResolveAffinalKinship](N'A', @DepthA, @DepthB, @GenderA, @GenderB, @SpouseAGender, @SpouseBGender, @ParentSideGender, @IsBBranchSenior, @SpouseInfo);

        IF @DepthA = 0 AND @DepthB IN (1, 2, 3)
            RETURN [genealogy].[fn_ResolveAffinalKinship](N'B', @DepthA, @DepthB, @GenderA, @GenderB, @SpouseAGender, @SpouseBGender, @ParentSideGender, @IsBBranchSenior, @SpouseInfo);

        IF @DepthB = 0 AND @DepthA IN (1, 2, 3)
            RETURN [genealogy].[fn_ResolveAffinalKinship](N'A', @DepthA, @DepthB, @GenderA, @GenderB, @SpouseAGender, @SpouseBGender, @ParentSideGender, @IsBBranchSenior, @SpouseInfo);
    END;

    -- Dự phòng cho các bậc quá xa
    RETURN CONCAT(N'Quan hệ họ hàng qua hôn nhân', @LinkNote, N' — ',
        [genealogy].[fn_ResolveVietnameseKinship](@DepthA, @DepthB, @GenderA, @GenderB, @ParentSideGender, @IsBBranchSenior));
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
        CONCAT(
            N'Bài viết cộng đồng #',
            UPPER(LEFT(CONVERT(NVARCHAR(36), p.[Id]), 8)),
            N' - ',
            COALESCE(NULLIF(LTRIM(RTRIM(u.[FullName])), N''), N'Thành viên')
        )                                                AS [Title],
        p.[Content]                                      AS [RawContent],
        COALESCE(kc.[CurrentStatus], N'unindexed')       AS [SyncStatus],
        CAST(p.[CreatedAt] AS DATETIME2(0))              AS [CreatedAt]
    FROM [community].[Posts] AS p
    LEFT JOIN [core].[Users] AS u ON u.[UserId] = p.[UserId]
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
        CONCAT(
            N'Di sản #',
            UPPER(LEFT(CONVERT(NVARCHAR(36), i.[Id]), 8)),
            N' - ',
            i.[Title]
        )                                                AS [Title],
        CONCAT_WS(
            N'. ',
            NULLIF(LTRIM(RTRIM(i.[Title])), N''),
            NULLIF(LTRIM(RTRIM(i.[Description])), N''),
            NULLIF(LTRIM(RTRIM(i.[Content])), N'')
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