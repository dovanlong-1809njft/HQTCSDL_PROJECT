# FamilyConnect

**FamilyConnect** là đồ án môn **Hệ quản trị cơ sở dữ liệu (HQTCSDL)**: nền tảng cộng đồng gia đình số giúp quản lý cây gia phả, tra cứu danh bạ nhân khẩu học, kết nối bài viết cộng đồng, tổ chức sự kiện & nhắc lịch, lưu giữ di sản & bảng vàng vinh danh, quản trị hệ thống & sao lưu, cùng **Trợ lý AI Gia phả (RAG + Giải thích quan hệ & cách xưng hô tiếng Việt 5 biến)**.

Dự án lấy **Microsoft SQL Server 2025 và T-SQL** làm trọng tâm (Closure Table `MemberClosure`, Ràng buộc toàn vẹn, Filtered/Covering Index, View, Scalar & Table-Valued Function, Stored Procedure, Transaction & `sp_getapplock`, Trigger tự động đồng bộ, Phân quyền RBAC và Sao lưu/Phục hồi `.bak`), kết hợp ứng dụng **Web (React / Vite)**, **Backend (FastAPI)**, **Background Worker** và **Mobile (Flutter Android)**.

**28 bảng · 5 schema · 36 khóa ngoại · 14 bộ Stored Procedures · 5 bộ Views/Functions · 5 bộ Triggers**

---

## 1. Cấu trúc thư mục dự án

```text
HQTCSDL_PROJECT/
├── apps/
│   ├── backend/                     # FastAPI REST API + SQLAlchemy + mssql-python
│   │   ├── app/
│   │   │   ├── api/router.py        # Đăng ký toàn bộ router nghiệp vụ (/api/*)
│   │   │   ├── core/                # Cấu hình, kết nối SQL Server, JWT, RBAC, Maintenance mode
│   │   │   ├── domains/
│   │   │   │   ├── identity/        # Đăng ký, đăng nhập, xác thực JWT (/api/auth)
│   │   │   │   ├── genealogy/       # Cây gia phả, chi họ, thành viên, cha-con, hôn nhân (/api/genealogy)
│   │   │   │   ├── directory/       # Danh bạ nhân khẩu học, học vấn, công tác (/api/directory)
│   │   │   │   ├── community/       # Bài viết, bình luận, cảm xúc, báo cáo, upload ảnh/video/PDF (/api/community)
│   │   │   │   ├── events/          # Sự kiện dòng họ, RSVP, nhắc lịch, album ảnh, vinh danh (/api/events)
│   │   │   │   ├── heritage/        # Tư liệu di sản (document, story, photo) (/api/heritage)
│   │   │   │   ├── notifications/   # Hộp thư thông báo, bộ lọc theo loại, FCM device tokens (/api/notifications)
│   │   │   │   ├── admin/           # Duyệt thành viên, người dùng, kiểm duyệt, cấu hình, audit, backup (/api/admin)
│   │   │   │   └── ai_assistant/    # RAG Vector Search, Xưng hô 5 biến, Tóm tắt, Đề xuất, Lịch sử Chat (/api/ai)
│   │   │   ├── shared/              # Base models, enums, phân trang
│   │   │   └── main.py              # Entrypoint FastAPI (/api, /media, /health)
│   │   └── requirements.txt
│   ├── web/                         # Ứng dụng Web React 18 + Vite + Tailwind CSS
│   │   ├── public/media/            # Kho tư liệu tĩnh offline (38 ảnh .jpg & 3 văn bản .pdf mẫu)
│   │   └── src/
│   │       ├── app/App.jsx          # Định tuyến ứng dụng (React Router)
│   │       ├── features/            # Các phân hệ: auth, dashboard, family-tree, genealogy, directory,
│   │       │                        # community, events, heritage, notifications, ai-assistant,
│   │       │                        # member-approval, reports, admin-config, backups
│   │       └── shared/              # Layouts (Sidebar, Navbar), components, API client, xử lý media
│   ├── worker/                      # Tiến trình nền chạy định kỳ (Event reminders, Event completion, FCM push)
│   │   ├── jobs/                    # event_reminder.py, event_completion.py, push_notification.py
│   │   ├── scheduler.py             # Vòng lặp điều phối công việc nền
│   │   └── run_once.py
│   └── mobile/                      # Ứng dụng di động Flutter (Android)
│       ├── lib/                     # Màn hình Lịch sự kiện, Cộng đồng, Danh bạ, Di sản, Hồ sơ, Nhắc lịch
│       └── android/
├── database/                        # Toàn bộ mã nguồn T-SQL (SQL Server 2019/2022/2025)
│   ├── schema/                      # 00_schemas.sql -> 11_push_devices.sql (28 bảng & ràng buộc)
│   ├── views/                       # 01_core_views.sql -> 05_ai_reports_views.sql (Views & Functions)
│   ├── procedures/                  # 01_core_procs.sql -> 14_push_devices_procs.sql (Stored Procedures)
│   ├── triggers/                    # 01_core_triggers.sql -> 05_ai_reports_triggers.sql (Triggers)
│   ├── seed/01_seed.sql             # Dữ liệu mẫu toàn diện (2 dòng họ, 22 thành viên, gia phả 4 đời...)
│   ├── shared/06_permissions.sql    # Phân quyền Database Roles ở tầng SQL Server
│   ├── perf/                        # Kịch bản đo kiểm hiệu năng & tối ưu hóa truy vấn MemberClosure
│   ├── migrate.py                   # Công cụ tự động chạy migration khi khởi động Docker
│   ├── init.ps1                     # Script khởi tạo nhanh trên Windows / SSMS
│   └── init.sh                      # Script khởi tạo nhanh trên Linux / macOS / Docker
├── infra/docker/                    # Dockerfile đa tầng (backend + web) và cấu hình nginx reverse proxy
├── tests/                           # Bộ kiểm thử tự động: unit, api, database (T-SQL), e2e (Playwright)
├── docs/                            # Tài liệu đặc tả yêu cầu, kiến trúc, ERD, API spec, hướng dẫn triển khai
└── docker-compose.yml               # Khởi chạy toàn bộ hệ thống (db, db-migrate, backend, frontend, worker)
```

---

## 2. Yêu cầu nghiệp vụ & Phân hệ chức năng

| Không gian                | Mục tiêu nghiệp vụ & Tính năng đã triển khai                                                                                                                |
| ------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Gia phả & Cây phả hệ**  | Quản lý dòng họ, chi nhánh, hồ sơ thành viên (kèm giới tính `Gender`), quan hệ cha/mẹ – con, hôn nhân và bảng bao đóng `genealogy.MemberClosure`.           |
| **Danh bạ nhân khẩu học** | Tìm kiếm/lọc theo thế hệ, chi nhánh, nơi ở, nghề nghiệp, học vấn; thống kê biểu đồ **Phân bố nhóm độ tuổi** & **Tỷ lệ giới tính**; xuất CSV/PDF.            |
| **Cộng đồng**             | Đăng bài viết (sắp xếp mới nhất lên đầu), ghim thông báo, đính kèm ảnh/video, bình luận, thả cảm xúc bài viết & bình luận, báo cáo vi phạm.                 |
| **Sự kiện & Vinh danh**   | Tổ chức sự kiện dòng họ, phản hồi tham dự (RSVP), đặt lịch nhắc hẹn, thư viện ảnh sự kiện, và Bảng vàng vinh danh thành tựu (đính kèm ảnh/PDF).             |
| **Di sản gia tộc**        | Lưu giữ và tra cứu tài liệu (`document` — hỗ trợ xem trực tiếp PDF), câu chuyện (`story`) và hình ảnh lịch sử (`photo`).                                    |
| **Thông báo thông minh**  | Chấm đỏ thông báo chưa đọc, luồng sự kiện 2 bước (_Có sự kiện mới_ & _Sự kiện bắt đầu_ khi chọn Tham gia), vinh danh thành tựu, phân quyền tab.             |
| **Quản trị & Sao lưu**    | Xét duyệt xác minh thành viên, quản lý tài khoản & kiểm duyệt, cấu hình hệ thống, nhật ký `AuditLog`, sao lưu/phục hồi CSDL (`.bak`), xuất CSV/PDF.         |
| **Trợ lý AI Gia phả**     | Tìm kiếm ngữ nghĩa Vector Cosine (`fn_CosineSimilarity`), Giải thích quan hệ & cách xưng hô tiếng Việt 5 biến, Tóm tắt tư liệu, Đề xuất, Xuất lịch sử Chat. |

### Vai trò người dùng (RBAC)

| Vai trò       | Quyền hạn trong hệ thống                                                                                                     |
| ------------- | ---------------------------------------------------------------------------------------------------------------------------- |
| `admin`       | Toàn quyền quản trị hệ thống, tài khoản, phân quyền, kiểm duyệt, cấu hình, xem `AuditLog`, sao lưu & phục hồi CSDL (`.bak`). |
| `family_head` | Quản lý dòng họ / chi nhánh được giao, duyệt yêu cầu xác minh thành viên, cập nhật cây gia phả, tổ chức sự kiện & vinh danh. |
| `member`      | Xem cây gia phả, cập nhật hồ sơ cá nhân (học vấn, công việc), tham gia cộng đồng, RSVP sự kiện, đóng góp di sản, sử dụng AI. |
| `guest`       | Tài khoản khách chỉ xem thông tin giới hạn hoặc chờ gửi yêu cầu liên kết hồ sơ thành viên.                                   |

### Các quy tắc toàn vẹn dữ liệu nổi bật trên SQL Server

- **Liên kết tài khoản 1–1:** Filtered Unique Index `UX_Members_UserId` đảm bảo một tài khoản `core.Users` gắn tối đa một hồ sơ `genealogy.Members` (nhưng hồ sơ gia phả của các bậc tiền nhân có thể có `UserId = NULL`).
- **Bảng bao đóng `genealogy.MemberClosure` & Chống chu trình:** Stored Procedure `genealogy.usp_AddChildNode` sử dụng khóa giao dịch `sp_getapplock`, kiểm tra tối đa 2 cha/mẹ, chặn tự thân và chặn chu trình huyết thống trước khi cập nhật bao đóng.
- **Chặn kết hôn cận huyết:** Stored Procedure `genealogy.usp_AddMarriage` tự chuẩn hóa thứ tự `Spouse1Id < Spouse2Id` và kiểm tra trên `MemberClosure` để chặn kết hôn cận huyết trong phạm vi 3 đời hoặc trực hệ.
- **Thuật toán xưng hô tiếng Việt 5 biến:** Hàm `genealogy.fn_ResolveVietnameseKinship` và SP `genealogy.usp_FindRelationshipPath` kết hợp `DepthA`, `DepthB`, `GenderA`, `GenderB`, `ParentAGender` (`LineageSide`: Nội/Ngoại), `IsBBranchSenior` (so sánh `BirthDate` tại nút phân nhánh `Depth = 1` dưới tổ tiên chung gần nhất LCA) và bảng `genealogy.Marriages` để suy luận chính xác danh xưng trực hệ, 8 nhánh bàng hệ (`Bác trai`, `Bác gái`, `Chú`, `Thím`, `Cô`, `Dượng`, `Cậu`, `Mợ`, `Dì`), anh/chị/em ruột & họ, và thông gia/dâu/rể.
- **Tự động đánh dấu đồng bộ Vector AI:** Các Trigger trên `heritage.Items`, `community.Posts` và `genealogy.Members` tự động chuyển trạng thái `SyncStatus = 'pending'` trong `heritage.KnowledgeChunks` khi nội dung gốc thay đổi.

---

## 3. Công nghệ sử dụng

| Thành phần            | Công nghệ                                                                                                                                      |
| --------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------- |
| **Database**          | Microsoft SQL Server 2025, T-SQL (Closure Table, Views, TVF/Scalar Functions, SPs, Triggers)                                                   |
| **Backend API**       | Python 3.12+, FastAPI, SQLAlchemy 2, `mssql-python`, PyJWT (HS256), Argon2, Pillow, FFmpeg                                                     |
| **AI & Vector RAG**   | Google GenAI SDK (`google-genai`), Model Failover (`gemini-3.8-flash` $\rightarrow$ `gemini-3.5-flash`...), `gemini-embedding-001` (256 chiều) |
| **Frontend Web**      | React 18, Vite 6, Tailwind CSS, React Router, Axios, TanStack Query, React Hook Form                                                           |
| **Background Worker** | Python Scheduler (`apps/worker/scheduler.py`) xử lý nhắc hẹn, hoàn tất sự kiện & đẩy FCM                                                       |
| **Mobile App**        | Flutter (Dart) cho Android (`apps/mobile`)                                                                                                     |
| **Triển khai & Test** | Docker Compose, Nginx, Pytest, Playwright E2E, Node Test Runner                                                                                |

---

## 4. Kiến trúc hệ thống

```mermaid
flowchart LR
    subgraph CLIENT["Ứng dụng Người dùng"]
        WEB["Web App<br/>React 18 / Vite"]
        MOBILE["Mobile App<br/>Flutter Android"]
    end

    PROXY["Nginx / Vite Proxy<br/>/api & /media"]

    subgraph SERVER["Backend · FastAPI"]
        ROUTER["API Router (/api)"]
        AUTH["Identity & RBAC<br/>JWT, Users, Roles"]
        GEN["Genealogy & Directory<br/>Cây gia phả, Nhân khẩu học"]
        SOC["Community & Events<br/>Bài viết, Sự kiện, Media"]
        HER["Heritage & Honors<br/>Di sản, Vinh danh"]
        NOTIF["Notifications & FCM<br/>Hộp thư, Device Tokens"]
        ADM["Admin & Backups<br/>Duyệt hồ sơ, Audit, .bak"]
        AI["AI Assistant (RAG)<br/>Vector Search, Xưng hô 5 biến"]
    end

    WORKER["Background Worker<br/>Reminders, Completion, FCM"]
    DB[("SQL Server 2025<br/>5 schema · 28 bảng")]
    GEMINI["Google Gemini API<br/>Embedding & Chat Failover"]

    WEB --> PROXY --> ROUTER
    MOBILE --> ROUTER
    ROUTER --> AUTH & GEN & SOC & HER & NOTIF & ADM & AI
    AUTH & GEN & SOC & HER & NOTIF & ADM & AI --> DB
    AI --> GEMINI
    WORKER --> DB

    classDef client fill:#edf4ff,stroke:#6386ad,color:#264768;
    classDef api fill:#e7f1eb,stroke:#37735b,color:#183e30;
    classDef data fill:#fff3df,stroke:#b88b45,color:#674d26;
    class WEB,MOBILE,PROXY client;
    class ROUTER,AUTH,GEN,SOC,HER,NOTIF,ADM,AI,WORKER api;
    class DB,GEMINI data;
```

---

## 5. Thiết kế Cơ sở dữ liệu (ERD — 28 bảng · 5 schema · 36 khóa ngoại)

| Schema      | Số bảng | Các bảng trong Schema                                                                                                                                                                     |
| ----------- | ------: | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `core`      |       5 | `Users`, `Families`, `Branches`, `MemberVerifications`, `SystemConfigs`                                                                                                                   |
| `genealogy` |       6 | `Members` (có `Gender`), `ParentChild`, `Marriages`, `Educations`, `WorkHistories`, `MemberClosure`                                                                                       |
| `community` |      12 | `Posts`, `PostMedia`, `Comments`, `Reactions`, `CommentReactions`, `Events`, `EventParticipants`, `EventReminders`, `EventGalleries`, `ReportedContents`, `Notifications`, `DeviceTokens` |
| `heritage`  |       3 | `Items`, `Honors`, `KnowledgeChunks`                                                                                                                                                      |
| `reports`   |       2 | `AuditLog`, `AiChatMessages`                                                                                                                                                              |

<details>
<summary><strong>Mở sơ đồ ERD đầy đủ: 28 bảng · 5 schema · 36 khóa ngoại</strong></summary>

```mermaid
erDiagram
    direction LR
    CORE_USERS {
        uniqueidentifier UserId PK
        nvarchar Email UK
        nvarchar PasswordHash
        nvarchar FullName
        nvarchar Role
        bit IsActive
        datetime2 CreatedAt
    }
    CORE_FAMILIES {
        uniqueidentifier Id PK
        nvarchar Name
        datetime2 CreatedAt
    }
    CORE_BRANCHES {
        uniqueidentifier Id PK
        uniqueidentifier FamilyId FK
        nvarchar Name
        datetime2 CreatedAt
    }
    CORE_MEMBER_VERIFICATIONS {
        uniqueidentifier Id PK
        uniqueidentifier UserId FK
        uniqueidentifier MemberId FK
        nvarchar Status
        datetime2 CreatedAt
    }
    CORE_SYSTEM_CONFIGS {
        varchar ConfigKey PK
        nvarchar_max ConfigValue
        nvarchar Description
        datetime2 UpdatedAt
    }
    GENEALOGY_MEMBERS {
        uniqueidentifier Id PK
        uniqueidentifier FamilyId FK
        uniqueidentifier BranchId FK "nullable"
        uniqueidentifier UserId FK "nullable, unique"
        nvarchar FullName
        nvarchar Gender "male/female/other"
        date BirthDate "nullable"
        nvarchar Location "nullable"
        datetime2 CreatedAt
    }
    GENEALOGY_PARENT_CHILD {
        uniqueidentifier Id PK
        uniqueidentifier ParentId FK
        uniqueidentifier ChildId FK
        datetime2 CreatedAt
    }
    GENEALOGY_MARRIAGES {
        uniqueidentifier Id PK
        uniqueidentifier Spouse1Id FK
        uniqueidentifier Spouse2Id FK
        date MarriedDate "nullable"
        datetime2 CreatedAt
    }
    GENEALOGY_EDUCATIONS {
        uniqueidentifier Id PK
        uniqueidentifier MemberId FK
        nvarchar Institution
        nvarchar Degree
        date StartDate
        date EndDate
        datetime2 CreatedAt
    }
    GENEALOGY_WORK_HISTORIES {
        uniqueidentifier Id PK
        uniqueidentifier MemberId FK
        nvarchar Company
        nvarchar Position
        date StartDate
        date EndDate
        datetime2 CreatedAt
    }
    GENEALOGY_MEMBER_CLOSURE {
        uniqueidentifier AncestorId PK,FK
        uniqueidentifier DescendantId PK,FK
        int Depth
        datetime2 CreatedAt
    }
    COMMUNITY_POSTS {
        uniqueidentifier Id PK
        uniqueidentifier UserId
        uniqueidentifier FamilyId
        nvarchar_max Content
        bit IsAnnouncement
        datetime2 CreatedAt
    }
    COMMUNITY_POST_MEDIA {
        uniqueidentifier Id PK
        uniqueidentifier PostId FK
        nvarchar MediaUrl
        nvarchar MediaType
        datetime2 CreatedAt
    }
    COMMUNITY_COMMENTS {
        uniqueidentifier Id PK
        uniqueidentifier PostId FK
        uniqueidentifier UserId
        nvarchar Content
        datetime2 CreatedAt
    }
    COMMUNITY_REACTIONS {
        uniqueidentifier Id PK
        uniqueidentifier PostId FK
        uniqueidentifier UserId
        nvarchar Type
        datetime2 CreatedAt
    }
    COMMUNITY_COMMENT_REACTIONS {
        uniqueidentifier Id PK
        uniqueidentifier CommentId FK
        uniqueidentifier UserId FK
        nvarchar Type
        datetime2 CreatedAt
        datetime2 UpdatedAt
    }
    COMMUNITY_EVENTS {
        uniqueidentifier Id PK
        uniqueidentifier FamilyId
        nvarchar Title
        datetime2 EventDate
        datetime2 EndDate "nullable"
        nvarchar Location
        bit CompletionEnabled
        datetime2 CompletionHandledAt "nullable"
        datetime2 CreatedAt
    }
    COMMUNITY_EVENT_PARTICIPANTS {
        uniqueidentifier Id PK
        uniqueidentifier EventId FK
        uniqueidentifier MemberId
        nvarchar RsvpStatus
        datetime2 CreatedAt
    }
    COMMUNITY_EVENT_REMINDERS {
        uniqueidentifier Id PK
        uniqueidentifier EventId FK
        uniqueidentifier UserId FK "nullable"
        datetime2 ReminderTime
        nvarchar Status
        datetime2 CreatedAt
    }
    COMMUNITY_EVENT_GALLERIES {
        uniqueidentifier Id PK
        uniqueidentifier EventId FK
        nvarchar MediaUrl
        uniqueidentifier UploadedBy FK
        datetime2 CreatedAt
    }
    COMMUNITY_REPORTED_CONTENTS {
        uniqueidentifier Id PK
        uniqueidentifier TargetId
        nvarchar TargetType
        uniqueidentifier ReportedBy FK
        nvarchar Reason
        nvarchar Status
        datetime2 CreatedAt
    }
    COMMUNITY_NOTIFICATIONS {
        uniqueidentifier Id PK
        uniqueidentifier UserId FK
        uniqueidentifier FamilyId FK
        uniqueidentifier EventId FK "nullable"
        uniqueidentifier ReminderId "nullable"
        varchar NotificationType
        uniqueidentifier SourceId "nullable"
        nvarchar Title
        nvarchar Body
        datetime2 CreatedAt
        datetime2 ReadAt "nullable"
        datetime2 PushedAt "nullable"
    }
    COMMUNITY_DEVICE_TOKENS {
        uniqueidentifier Id PK
        uniqueidentifier UserId FK
        nvarchar Token UK
        nvarchar Platform
        datetime2 CreatedAt
        datetime2 LastSeenAt
    }
    HERITAGE_ITEMS {
        uniqueidentifier Id PK
        uniqueidentifier FamilyId FK
        uniqueidentifier CreatedByUserId FK
        nvarchar Type
        nvarchar Title
        nvarchar Description "nullable"
        nvarchar_max Content "nullable"
        nvarchar MediaUrl "nullable"
        datetime2 CreatedAt
    }
    HERITAGE_HONORS {
        uniqueidentifier Id PK
        uniqueidentifier MemberId FK
        nvarchar Title
        nvarchar Description
        date DateAwarded
        datetime2 CreatedAt
    }
    HERITAGE_KNOWLEDGE_CHUNKS {
        uniqueidentifier Id PK
        uniqueidentifier FamilyId FK
        nvarchar SourceType
        uniqueidentifier SourceId
        int ChunkIndex
        nvarchar ChunkText
        nvarchar SummaryText "nullable"
        nvarchar_max EmbeddingJson "nullable"
        nvarchar SyncStatus
        datetime2 UpdatedAt
        datetime2 CreatedAt
    }
    REPORTS_AUDIT_LOG {
        uniqueidentifier Id PK
        uniqueidentifier UserId FK "nullable"
        nvarchar Action
        datetime2 CreatedAt
    }
    REPORTS_AI_CHAT_MESSAGES {
        uniqueidentifier Id PK
        uniqueidentifier FamilyId FK
        uniqueidentifier UserId FK
        nvarchar QueryType
        nvarchar Question
        nvarchar_max Answer
        nvarchar_max ReferencedSourceIds "nullable"
        datetime2 CreatedAt
    }

    CORE_FAMILIES ||..o{ CORE_BRANCHES : has
    CORE_FAMILIES ||..o{ GENEALOGY_MEMBERS : contains
    CORE_BRANCHES o|..o{ GENEALOGY_MEMBERS : groups
    CORE_USERS o|..o| GENEALOGY_MEMBERS : linked_account
    CORE_USERS ||..o{ CORE_MEMBER_VERIFICATIONS : requests
    GENEALOGY_MEMBERS ||..o{ CORE_MEMBER_VERIFICATIONS : verified_member
    GENEALOGY_MEMBERS ||..o{ GENEALOGY_PARENT_CHILD : parent
    GENEALOGY_MEMBERS ||..o{ GENEALOGY_PARENT_CHILD : child
    GENEALOGY_MEMBERS ||..o{ GENEALOGY_MARRIAGES : spouse1
    GENEALOGY_MEMBERS ||..o{ GENEALOGY_MARRIAGES : spouse2
    GENEALOGY_MEMBERS ||..o{ GENEALOGY_EDUCATIONS : studied
    GENEALOGY_MEMBERS ||..o{ GENEALOGY_WORK_HISTORIES : worked
    GENEALOGY_MEMBERS ||..o{ GENEALOGY_MEMBER_CLOSURE : ancestor
    GENEALOGY_MEMBERS ||..o{ GENEALOGY_MEMBER_CLOSURE : descendant

    COMMUNITY_POSTS ||..o{ COMMUNITY_POST_MEDIA : attaches
    COMMUNITY_POSTS ||..o{ COMMUNITY_COMMENTS : has
    COMMUNITY_POSTS ||..o{ COMMUNITY_REACTIONS : receives
    COMMUNITY_COMMENTS ||..o{ COMMUNITY_COMMENT_REACTIONS : receives
    CORE_USERS ||..o{ COMMUNITY_COMMENT_REACTIONS : reacts

    COMMUNITY_EVENTS ||..o{ COMMUNITY_EVENT_PARTICIPANTS : has
    COMMUNITY_EVENTS ||..o{ COMMUNITY_EVENT_REMINDERS : schedules
    CORE_USERS o|..o{ COMMUNITY_EVENT_REMINDERS : personal_reminder
    COMMUNITY_EVENTS ||..o{ COMMUNITY_EVENT_GALLERIES : contains
    CORE_USERS ||..o{ COMMUNITY_EVENT_GALLERIES : uploads
    CORE_USERS ||..o{ COMMUNITY_REPORTED_CONTENTS : reports

    CORE_USERS ||..o{ COMMUNITY_NOTIFICATIONS : inbox
    CORE_FAMILIES ||..o{ COMMUNITY_NOTIFICATIONS : family_scope
    COMMUNITY_EVENTS o|..o{ COMMUNITY_NOTIFICATIONS : notifies
    CORE_USERS ||..o{ COMMUNITY_DEVICE_TOKENS : registers_device

    GENEALOGY_MEMBERS ||..o{ HERITAGE_HONORS : receives
    CORE_FAMILIES ||..o{ HERITAGE_ITEMS : preserves
    CORE_USERS ||..o{ HERITAGE_ITEMS : contributes
    CORE_FAMILIES ||..o{ HERITAGE_KNOWLEDGE_CHUNKS : stores

    CORE_USERS o|..o{ REPORTS_AUDIT_LOG : performs
    CORE_FAMILIES ||..o{ REPORTS_AI_CHAT_MESSAGES : contains
    CORE_USERS ||..o{ REPORTS_AI_CHAT_MESSAGES : asks
```

</details>

---

## 6. Danh mục API chính

Backend chạy tại `http://localhost:8000`, tài liệu OpenAPI (Swagger) tại `http://localhost:8000/docs`.

| Phân hệ                                  | Đường dẫn tiêu biểu                                                                                                                                                                                                                                | Mô tả chức năng                                                                                                                                                                                                           |
| :--------------------------------------- | :------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | :------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| **Health & Settings**                    | `GET /health`<br/>`GET /api/settings/public`                                                                                                                                                                                                       | Kiểm tra trạng thái dịch vụ và cấu hình công khai (chế độ bảo trì, thông báo banner).                                                                                                                                     |
| **Identity (`/api/auth`)**               | `POST /api/auth/register`<br/>`POST /api/auth/login`<br/>`GET /api/auth/me`                                                                                                                                                                        | Đăng ký tài khoản mới (`member`), đăng nhập nhận JWT (HS256) và lấy thông tin người dùng hiện tại.                                                                                                                        |
| **Genealogy (`/api/genealogy`)**         | `GET /api/genealogy/profile`<br/>`GET /api/genealogy/families/{id}/branches`<br/>`GET /api/genealogy/families/{id}/members`<br/>`GET /api/genealogy/families/{id}/relations`<br/>`POST /api/genealogy/verifications`                               | Quản lý hồ sơ cá nhân, chi nhánh, thành viên (kèm `gender`), cây phả hệ (`fn_GetAncestors`, `fn_GetDescendants`), thêm quan hệ cha-con (`usp_AddChildNode`), hôn nhân (`usp_AddMarriage`) và gửi yêu cầu xác minh hồ sơ.  |
| **Directory (`/api/directory`)**         | `GET /api/directory`<br/>`GET /api/directory/{member_id}`<br/>`POST/PUT/DELETE /api/directory/{member_id}/{resource}`                                                                                                                              | Tìm kiếm danh bạ nhân khẩu học (`usp_SearchDirectory`), xem và cập nhật lịch sử học vấn (`educations`) & công tác (`work`).                                                                                               |
| **Community (`/api/community`)**         | `GET/POST /api/community/posts`<br/>`POST /api/community/posts/{id}/comments`<br/>`POST /api/community/posts/{id}/reactions`<br/>`POST /api/community/comments/{id}/reactions`<br/>`POST /api/community/reports`<br/>`POST /api/community/uploads` | Bảng tin dòng họ (sắp xếp mới nhất lên đầu), bình luận, cảm xúc bài viết & bình luận, báo cáo nội dung vi phạm, tải lên ảnh (`.jpg`, `.png`, `.webp`), video (`.mp4`, `.webm`, `.mov`) và tài liệu (`.pdf`).              |
| **Events (`/api/events`)**               | `GET/POST /api/events`<br/>`POST /api/events/{id}/rsvp`<br/>`POST /api/events/{id}/reminders`<br/>`POST /api/events/{id}/gallery`<br/>`GET/POST/DELETE /api/events/honors`                                                                         | Quản lý sự kiện gia tộc, phản hồi tham dự (`Going`, `Maybe`, `Declined`), nhắc hẹn, thư viện ảnh sự kiện và Bảng vàng vinh danh thành tựu (hỗ trợ đính kèm minh chứng ảnh/PDF).                                           |
| **Heritage (`/api/heritage`)**           | `GET /api/heritage/families`<br/>`GET/POST /api/heritage/items`<br/>`PUT/DELETE /api/heritage/items/{id}`                                                                                                                                          | Quản lý kho tư liệu di sản dòng họ (`document`, `story`, `photo`) qua Stored Procedures và Trigger kiểm tra toàn vẹn.                                                                                                     |
| **Notifications (`/api/notifications`)** | `GET /api/notifications`<br/>`POST /api/notifications/read`<br/>`POST /api/notifications/read-all`<br/>`POST/DELETE /api/notifications/devices`                                                                                                    | Hộp thư thông báo hợp nhất (nhắc lịch, sự kiện mới, sự kiện bắt đầu, bài viết cộng đồng, vinh danh thành tựu, quản trị), đánh dấu đã đọc và đăng ký thiết bị FCM.                                                         |
| **Admin (`/api/admin`)**                 | `GET/POST /api/admin/verifications`<br/>`GET/PATCH /api/admin/users`<br/>`GET/POST /api/admin/moderation`<br/>`GET /api/admin/dashboard`<br/>`GET /api/admin/audit-logs`<br/>`GET/PUT /api/admin/configs`<br/>`GET/POST /api/admin/backups`        | Phê duyệt liên kết hồ sơ thành viên, quản lý tài khoản & vai trò, xử lý báo cáo vi phạm, thống kê Dashboard & Báo cáo, tra cứu nhật ký hệ thống, cấu hình và sao lưu/phục hồi file `.bak`.                                |
| **AI Assistant (`/api/ai`)**             | `POST /api/ai/sync-pending`<br/>`POST /api/ai/semantic-search`<br/>`POST /api/ai/explain-relationship`<br/>`POST /api/ai/summarize`<br/>`POST /api/ai/recommendations`<br/>`GET/DELETE /api/ai/chat-history`                                       | Đồng bộ Vector theo lô, Hỏi đáp RAG bằng Cosine Similarity trên SQL Server, Giải thích quan hệ & cách xưng hô tiếng Việt 5 biến, Tóm tắt tư liệu, Đề xuất kết nối và Quản lý/Xuất lịch sử Chat (`.txt`, `.csv`, `.json`). |

---

## 7. Hướng dẫn khởi chạy dự án

### Cách 1: Chạy toàn bộ hệ thống bằng Docker Compose (Khuyên dùng)

1. Tạo file `.env` tại thư mục gốc (hoặc sao chép từ `.env.example`) và điền các biến môi trường:
   ```env
   MSSQL_SA_PASSWORD=YourStrong!Passw0rd
   MSSQL_DB=FamilyConnect
   JWT_SECRET_KEY=your-secret-jwt-key
   GEMINI_API_KEY=your-google-gemini-api-key
   GEMINI_CHAT_MODEL=gemini-3.8-flash
   GEMINI_EMBEDDING_MODEL=gemini-embedding-001
   GEMINI_EMBEDDING_DIM=256
   ```
2. Build và khởi chạy toàn bộ các container (`db`, `db-migrate`, `backend`, `frontend`, `worker`):
   ```bash
   docker compose up -d --build
   ```
3. Truy cập ứng dụng:
   - **Giao diện Web:** http://localhost:3000
   - **Backend Swagger UI:** http://localhost:8000/docs

### Cách 2: Khởi tạo CSDL trực tiếp trên Windows / SSMS

Nếu sử dụng SQL Server cài trực tiếp trên Windows kèm SSMS:

```powershell
# Windows Authentication (localhost)
.\database\init.ps1

# Hoặc dùng tài khoản SQL Server (sa)
.\database\init.ps1 -Server "localhost,1433" -User "sa" -Password "YourStrong!Passw0rd"
```

Chi tiết hướng dẫn chạy từng file T-SQL và kịch bản kiểm thử trên SSMS xem thêm tại [database/README.md](database/README.md) và [tests/README.md](tests/README.md).
