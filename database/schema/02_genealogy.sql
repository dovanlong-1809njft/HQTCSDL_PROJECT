--Thành viên và các quan hệ trong gia phả.
SET QUOTED_IDENTIFIER ON;
GO
USE [$(DB_NAME)];
GO

IF OBJECT_ID(N'genealogy.Members', N'U') IS NULL
BEGIN
    CREATE TABLE [genealogy].[Members]
    (
        [Id] UNIQUEIDENTIFIER NOT NULL
            CONSTRAINT [DF_Members_Id] DEFAULT NEWSEQUENTIALID(),
        [FamilyId] UNIQUEIDENTIFIER NOT NULL,
        [BranchId] UNIQUEIDENTIFIER NULL,
        [UserId] UNIQUEIDENTIFIER NULL,
        [FullName] NVARCHAR(200) NOT NULL,
        [Gender] NVARCHAR(10) NULL
            CONSTRAINT [CK_Members_Gender] CHECK ([Gender] IN (N'male', N'female', N'other')),
        [BirthDate] DATE NULL,
        [Location] NVARCHAR(300) NULL,
        [CreatedAt] DATETIME2(0) NOT NULL
            CONSTRAINT [DF_Members_CreatedAt] DEFAULT SYSUTCDATETIME(),
        CONSTRAINT [PK_Members] PRIMARY KEY ([Id]),
        CONSTRAINT [FK_Members_Families] FOREIGN KEY ([FamilyId])
            REFERENCES [core].[Families] ([Id]),
        CONSTRAINT [FK_Members_Branches] FOREIGN KEY ([BranchId])
            REFERENCES [core].[Branches] ([Id]),
        CONSTRAINT [FK_Members_Users] FOREIGN KEY ([UserId])
            REFERENCES [core].[Users] ([UserId])
    );
END;
GO

IF COL_LENGTH(N'genealogy.Members', N'Gender') IS NULL
BEGIN
    ALTER TABLE [genealogy].[Members]
        ADD [Gender] NVARCHAR(10) NULL
            CONSTRAINT [CK_Members_Gender] CHECK ([Gender] IN (N'male', N'female', N'other'));
END;
GO

-- Đồng bộ tự động giới tính cho 22 thành viên mẫu nếu cột Gender mới được thêm vào DB đang chạy
UPDATE [genealogy].[Members]
SET [Gender] = N'male'
WHERE [Gender] IS NULL
  AND [Id] IN (
      '44444444-4444-4444-4444-000000000001', -- Nguyễn Văn Cẩn
      '44444444-4444-4444-4444-000000000003', -- Nguyễn Văn Trường
      '44444444-4444-4444-4444-000000000005', -- Nguyễn Văn Hùng
      '44444444-4444-4444-4444-000000000007', -- Nguyễn Văn Phúc
      '44444444-4444-4444-4444-000000000010', -- Hoàng Văn Đức
      '44444444-4444-4444-4444-000000000012', -- Nguyễn Văn Minh
      '44444444-4444-4444-4444-000000000014', -- Đỗ Hoàng Nam
      '44444444-4444-4444-4444-000000000015', -- Nguyễn Quốc Khánh
      '44444444-4444-4444-4444-000000000016', -- Nguyễn Gia An
      '44444444-4444-4444-4444-000000000017', -- Đỗ Minh Khôi
      '44444444-4444-4444-4444-000000000018', -- Lê Minh Khai
      '44444444-4444-4444-4444-000000000020'  -- Lê Minh Tuấn
  );

UPDATE [genealogy].[Members]
SET [Gender] = N'female'
WHERE [Gender] IS NULL
  AND [Id] IN (
      '44444444-4444-4444-4444-000000000002', -- Lê Thị Tâm
      '44444444-4444-4444-4444-000000000004', -- Trần Thị Mai
      '44444444-4444-4444-4444-000000000006', -- Nguyễn Thị Lan
      '44444444-4444-4444-4444-000000000008', -- Phạm Thị Hoa
      '44444444-4444-4444-4444-000000000009', -- Nguyễn Thị Hạnh
      '44444444-4444-4444-4444-000000000011', -- Bùi Minh Châu
      '44444444-4444-4444-4444-000000000013', -- Nguyễn Thị Thảo
      '44444444-4444-4444-4444-000000000019', -- Ngô Thị Bình
      '44444444-4444-4444-4444-000000000021', -- Đặng Thị Ngọc
      '44444444-4444-4444-4444-000000000022'  -- Lê Thu Hà
  );
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [name] = N'UX_Members_UserId' AND [object_id] = OBJECT_ID(N'genealogy.Members'))
    CREATE UNIQUE INDEX [UX_Members_UserId] ON [genealogy].[Members] ([UserId]) WHERE [UserId] IS NOT NULL;
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [name] = N'IX_Members_Family_Branch' AND [object_id] = OBJECT_ID(N'genealogy.Members'))
    CREATE INDEX [IX_Members_Family_Branch] ON [genealogy].[Members] ([FamilyId], [BranchId]);
GO

IF OBJECT_ID(N'genealogy.ParentChild', N'U') IS NULL
BEGIN
    CREATE TABLE [genealogy].[ParentChild]
    (
        [Id] UNIQUEIDENTIFIER NOT NULL
            CONSTRAINT [DF_ParentChild_Id] DEFAULT NEWSEQUENTIALID(),
        [ParentId] UNIQUEIDENTIFIER NOT NULL,
        [ChildId] UNIQUEIDENTIFIER NOT NULL,
        [CreatedAt] DATETIME2(0) NOT NULL
            CONSTRAINT [DF_ParentChild_CreatedAt] DEFAULT SYSUTCDATETIME(),
        CONSTRAINT [PK_ParentChild] PRIMARY KEY ([Id]),
        CONSTRAINT [FK_ParentChild_Parent] FOREIGN KEY ([ParentId])
            REFERENCES [genealogy].[Members] ([Id]),
        CONSTRAINT [FK_ParentChild_Child] FOREIGN KEY ([ChildId])
            REFERENCES [genealogy].[Members] ([Id]),
        CONSTRAINT [UQ_ParentChild_Parent_Child] UNIQUE ([ParentId], [ChildId]),
        CONSTRAINT [CK_ParentChild_NotSelf] CHECK ([ParentId] <> [ChildId])
    );
END;
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [name] = N'IX_ParentChild_ChildId' AND [object_id] = OBJECT_ID(N'genealogy.ParentChild'))
    CREATE INDEX [IX_ParentChild_ChildId] ON [genealogy].[ParentChild] ([ChildId]);
GO

IF OBJECT_ID(N'genealogy.Marriages', N'U') IS NULL
BEGIN
    CREATE TABLE [genealogy].[Marriages]
    (
        [Id] UNIQUEIDENTIFIER NOT NULL
            CONSTRAINT [DF_Marriages_Id] DEFAULT NEWSEQUENTIALID(),
        [Spouse1Id] UNIQUEIDENTIFIER NOT NULL,
        [Spouse2Id] UNIQUEIDENTIFIER NOT NULL,
        [MarriedDate] DATE NULL,
        [CreatedAt] DATETIME2(0) NOT NULL
            CONSTRAINT [DF_Marriages_CreatedAt] DEFAULT SYSUTCDATETIME(),
        CONSTRAINT [PK_Marriages] PRIMARY KEY ([Id]),
        CONSTRAINT [FK_Marriages_Spouse1] FOREIGN KEY ([Spouse1Id])
            REFERENCES [genealogy].[Members] ([Id]),
        CONSTRAINT [FK_Marriages_Spouse2] FOREIGN KEY ([Spouse2Id])
            REFERENCES [genealogy].[Members] ([Id]),
        CONSTRAINT [UQ_Marriages_Spouses] UNIQUE ([Spouse1Id], [Spouse2Id]),
        CONSTRAINT [CK_Marriages_SpousesOrdered]
            CHECK (CONVERT(CHAR(36), [Spouse1Id]) < CONVERT(CHAR(36), [Spouse2Id]))
    );
END;
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [name] = N'IX_Marriages_Spouse2Id' AND [object_id] = OBJECT_ID(N'genealogy.Marriages'))
    CREATE INDEX [IX_Marriages_Spouse2Id] ON [genealogy].[Marriages] ([Spouse2Id]);
GO

-- Bảng Hồ sơ học vấn
IF OBJECT_ID(N'genealogy.Educations', N'U') IS NULL
BEGIN
    CREATE TABLE [genealogy].[Educations]
    (
        [Id] UNIQUEIDENTIFIER NOT NULL CONSTRAINT [DF_Educations_Id] DEFAULT NEWSEQUENTIALID(),
        [MemberId] UNIQUEIDENTIFIER NOT NULL,
        [Institution] NVARCHAR(200) NOT NULL,
        [Degree] NVARCHAR(200) NULL,
        [StartDate] DATE NULL,
        [EndDate] DATE NULL,
        [CreatedAt] DATETIME2(0) NOT NULL CONSTRAINT [DF_Educations_CreatedAt] DEFAULT SYSUTCDATETIME(),
        
        CONSTRAINT [PK_Educations] PRIMARY KEY ([Id]),
        CONSTRAINT [FK_Educations_Members] FOREIGN KEY ([MemberId]) 
            REFERENCES [genealogy].[Members] ([Id]) ON DELETE CASCADE
    );
END;
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [name] = N'IX_Educations_MemberId' AND [object_id] = OBJECT_ID(N'genealogy.Educations'))
    CREATE INDEX [IX_Educations_MemberId] ON [genealogy].[Educations] ([MemberId]);
GO

-- Bảng Lịch sử công tác
IF OBJECT_ID(N'genealogy.WorkHistories', N'U') IS NULL
BEGIN
    CREATE TABLE [genealogy].[WorkHistories]
    (
        [Id] UNIQUEIDENTIFIER NOT NULL CONSTRAINT [DF_WorkHistories_Id] DEFAULT NEWSEQUENTIALID(),
        [MemberId] UNIQUEIDENTIFIER NOT NULL,
        [Company] NVARCHAR(200) NOT NULL,
        [Position] NVARCHAR(200) NOT NULL,
        [StartDate] DATE NULL,
        [EndDate] DATE NULL,
        [CreatedAt] DATETIME2(0) NOT NULL CONSTRAINT [DF_WorkHistories_CreatedAt] DEFAULT SYSUTCDATETIME(),
        
        CONSTRAINT [PK_WorkHistories] PRIMARY KEY ([Id]),
        CONSTRAINT [FK_WorkHistories_Members] FOREIGN KEY ([MemberId]) 
            REFERENCES [genealogy].[Members] ([Id]) ON DELETE CASCADE
    );
END;
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [name] = N'IX_WorkHistories_MemberId' AND [object_id] = OBJECT_ID(N'genealogy.WorkHistories'))
    CREATE INDEX [IX_WorkHistories_MemberId] ON [genealogy].[WorkHistories] ([MemberId]);
GO

-- Bảng bao đóng (closure table): mọi cặp tổ tiên - hậu duệ
-- Depth = 0: chính nó; 1: cha/mẹ - con; 2: ông/bà - cháu; 3: cụ - chắt; ...
IF OBJECT_ID(N'genealogy.MemberClosure', N'U') IS NULL
BEGIN
    CREATE TABLE [genealogy].[MemberClosure]
    (
        [AncestorId] UNIQUEIDENTIFIER NOT NULL,
        [DescendantId] UNIQUEIDENTIFIER NOT NULL,
        [Depth] INT NOT NULL
            CONSTRAINT [DF_MemberClosure_Depth] DEFAULT 0,
        [CreatedAt] DATETIME2(0) NOT NULL
            CONSTRAINT [DF_MemberClosure_CreatedAt] DEFAULT SYSUTCDATETIME(),

        CONSTRAINT [PK_MemberClosure] PRIMARY KEY ([AncestorId], [DescendantId]),
        -- NO ACTION (không CASCADE) vì 2 FK cùng trỏ về Members sẽ gây lỗi multiple cascade paths
        CONSTRAINT [FK_MemberClosure_Ancestor] FOREIGN KEY ([AncestorId])
            REFERENCES [genealogy].[Members] ([Id]),
        CONSTRAINT [FK_MemberClosure_Descendant] FOREIGN KEY ([DescendantId])
            REFERENCES [genealogy].[Members] ([Id]),
        CONSTRAINT [CK_MemberClosure_Depth] CHECK ([Depth] >= 0),
        CONSTRAINT [CK_MemberClosure_SelfCheck] CHECK
        (
            ([Depth] = 0 AND [AncestorId] = [DescendantId])
            OR ([Depth] > 0 AND [AncestorId] <> [DescendantId])
        )
    );
END;
GO

-- Tìm tất cả tổ tiên của một thành viên
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [name] = N'IX_MemberClosure_Descendant_Depth' AND [object_id] = OBJECT_ID(N'genealogy.MemberClosure'))
    CREATE INDEX [IX_MemberClosure_Descendant_Depth] ON [genealogy].[MemberClosure] ([DescendantId], [Depth]) INCLUDE ([AncestorId]);
-- Tìm tất cả hậu duệ theo đời
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE [name] = N'IX_MemberClosure_Ancestor_Depth' AND [object_id] = OBJECT_ID(N'genealogy.MemberClosure'))
    CREATE INDEX [IX_MemberClosure_Ancestor_Depth] ON [genealogy].[MemberClosure] ([AncestorId], [Depth]) INCLUDE ([DescendantId]);
GO

-- Nạp dữ liệu ban đầu từ ParentChild (chỉ chạy khi bảng còn trống)
IF NOT EXISTS (SELECT 1 FROM [genealogy].[MemberClosure])
BEGIN
    ;WITH Tree AS
    (
        SELECT m.[Id] AS AncestorId, m.[Id] AS DescendantId, 0 AS Depth
        FROM [genealogy].[Members] m
        UNION ALL
        SELECT t.AncestorId, pc.[ChildId], t.Depth + 1
        FROM Tree t
        INNER JOIN [genealogy].[ParentChild] pc ON pc.[ParentId] = t.DescendantId
    )
    INSERT INTO [genealogy].[MemberClosure] ([AncestorId], [DescendantId], [Depth])
    SELECT AncestorId, DescendantId, MIN(Depth)
    FROM Tree
    GROUP BY AncestorId, DescendantId;
END;
GO   