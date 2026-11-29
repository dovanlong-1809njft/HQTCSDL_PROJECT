from datetime import datetime
from typing import Annotated
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Query
from sqlalchemy.orm import Session

from app.core.dependencies import get_current_user, get_db
from app.domains.genealogy.repository import rows
from app.domains.genealogy.services import run
from app.domains.heritage.repository import execute
from app.domains.identity.models import User

router = APIRouter(prefix="/notifications", tags=["notifications"])
DB = Annotated[Session, Depends(get_db)]
Actor = Annotated[User, Depends(get_current_user)]
ACCESS = """n.UserId=:actor AND EXISTS(SELECT 1 FROM core.Users u WHERE u.UserId=:actor AND u.Role IN ('admin','family_head','member'))
    AND (EXISTS(SELECT 1 FROM core.Users u WHERE u.UserId=:actor AND u.Role='admin')
    OR EXISTS(SELECT 1 FROM genealogy.Members m WHERE m.UserId=:actor AND m.FamilyId=n.FamilyId))"""

WEB_ACTIVITY_FEED_SQL = """
;WITH AccessibleFamilies AS (
    SELECT f.Id AS FamilyId, f.Name AS FamilyName
    FROM core.Families f
    WHERE EXISTS (
        SELECT 1 FROM core.Users u
        WHERE u.UserId = :actor AND u.IsActive = 1 AND u.Role IN (N'admin', N'family_head', N'member')
    )
    AND (
        EXISTS (SELECT 1 FROM core.Users u WHERE u.UserId = :actor AND u.Role = N'admin')
        OR EXISTS (SELECT 1 FROM genealogy.Members m WHERE m.UserId = :actor AND m.FamilyId = f.Id)
    )
),
FeedItems AS (
    -- 1A. Khi tạo sự kiện: Gửi thông báo "Có sự kiện mới" tới tất cả mọi người trong gia đình
    SELECT
        e.Id AS id,
        e.FamilyId AS family_id,
        e.Id AS event_id,
        CAST(CONCAT(N'Có sự kiện mới: ', e.Title) AS NVARCHAR(200)) AS title,
        CAST(
            CONCAT(
                N'Gia đình có sự kiện mới "', e.Title, N'" diễn ra lúc ',
                CONVERT(NVARCHAR(5), DATEADD(HOUR, 7, e.EventDate), 108),
                N' ngày ', CONVERT(NVARCHAR(10), DATEADD(HOUR, 7, e.EventDate), 103),
                CASE
                    WHEN e.Location IS NOT NULL AND LEN(LTRIM(RTRIM(e.Location))) > 0
                        THEN CONCAT(N' tại ', e.Location, N'.')
                    ELSE N'.'
                END,
                N' Hãy chọn Tham dự để nhận thông báo nhắc khi sự kiện bắt đầu.'
            ) AS NVARCHAR(600)
        ) AS body,
        CAST(e.CreatedAt AS DATETIME2(0)) AS created_at,
        CAST(NULL AS DATETIME2(0)) AS read_at,
        CAST('event_new' AS VARCHAR(20)) AS notification_type
    FROM community.Events e
    INNER JOIN AccessibleFamilies af ON af.FamilyId = e.FamilyId

    UNION ALL

    -- 1B. Khi thành viên chọn Tham dự (Going): Thêm 1 lần thông báo khi sự kiện bắt đầu
    SELECT
        ep.Id AS id,
        e.FamilyId AS family_id,
        e.Id AS event_id,
        CAST(CONCAT(N'Sự kiện bắt đầu: ', e.Title) AS NVARCHAR(200)) AS title,
        CAST(
            CONCAT(
                N'Sự kiện "', e.Title, N'" mà bạn đã lựa chọn tham gia bắt đầu lúc ',
                CONVERT(NVARCHAR(5), DATEADD(HOUR, 7, e.EventDate), 108),
                N' ngày ', CONVERT(NVARCHAR(10), DATEADD(HOUR, 7, e.EventDate), 103),
                CASE
                    WHEN e.Location IS NOT NULL AND LEN(LTRIM(RTRIM(e.Location))) > 0
                        THEN CONCAT(N' tại ', e.Location, N'.')
                    ELSE N'.'
                END
            ) AS NVARCHAR(600)
        ) AS body,
        CAST(
            CASE
                WHEN ep.CreatedAt > e.EventDate THEN ep.CreatedAt
                ELSE e.EventDate
            END AS DATETIME2(0)
        ) AS created_at,
        CAST(NULL AS DATETIME2(0)) AS read_at,
        CAST('event_start' AS VARCHAR(20)) AS notification_type
    FROM community.EventParticipants ep
    INNER JOIN community.Events e ON e.Id = ep.EventId
    INNER JOIN genealogy.Members m ON m.Id = ep.MemberId
    INNER JOIN AccessibleFamilies af ON af.FamilyId = e.FamilyId
    WHERE ep.RsvpStatus = N'Going'
      AND m.UserId = :actor
      AND e.EventDate <= SYSUTCDATETIME()

    UNION ALL

    -- 1C. Nhắc sinh nhật thành viên trong dòng họ
    SELECT
        m.Id AS id,
        m.FamilyId AS family_id,
        CAST(NULL AS UNIQUEIDENTIFIER) AS event_id,
        CAST(CONCAT(N'Nhắc sinh nhật thành viên: ', m.FullName) AS NVARCHAR(200)) AS title,
        CAST(
            CONCAT(
                N'Kỷ niệm ngày sinh nhật ', CONVERT(NVARCHAR(5), m.BirthDate, 103),
                N' của thành viên ', m.FullName,
                N' (sinh năm ', YEAR(m.BirthDate), N'). Hãy gửi lời chúc mừng tốt đẹp tới người thân!'
            ) AS NVARCHAR(600)
        ) AS body,
        CAST(m.CreatedAt AS DATETIME2(0)) AS created_at,
        CAST(NULL AS DATETIME2(0)) AS read_at,
        CAST('birthday' AS VARCHAR(20)) AS notification_type
    FROM genealogy.Members m
    INNER JOIN AccessibleFamilies af ON af.FamilyId = m.FamilyId
    WHERE m.BirthDate IS NOT NULL

    UNION ALL

    -- 2A. Tương tác cộng đồng: Bài viết mới trong bảng tin gia đình
    SELECT
        p.Id AS id,
        p.FamilyId AS family_id,
        CAST(NULL AS UNIQUEIDENTIFIER) AS event_id,
        CAST(CONCAT(N'Bài viết mới trong bảng tin: ', author.FullName) AS NVARCHAR(200)) AS title,
        CAST(LEFT(p.Content, 500) AS NVARCHAR(600)) AS body,
        CAST(p.CreatedAt AS DATETIME2(0)) AS created_at,
        CAST(NULL AS DATETIME2(0)) AS read_at,
        CAST('new_post' AS VARCHAR(20)) AS notification_type
    FROM community.Posts p
    INNER JOIN AccessibleFamilies af ON af.FamilyId = p.FamilyId
    INNER JOIN core.Users author ON author.UserId = p.UserId

    UNION ALL

    -- 2B. Tương tác cộng đồng: Bình luận mới vào bài viết
    SELECT
        c.Id AS id,
        p.FamilyId AS family_id,
        CAST(NULL AS UNIQUEIDENTIFIER) AS event_id,
        CAST(CONCAT(commenter.FullName, N' đã bình luận bài viết của ', postOwner.FullName) AS NVARCHAR(200)) AS title,
        CAST(
            CONCAT(
                N'"', LEFT(c.Content, 240),
                N'" — trên bài viết: "', LEFT(p.Content, 120), N'"'
            ) AS NVARCHAR(600)
        ) AS body,
        CAST(c.CreatedAt AS DATETIME2(0)) AS created_at,
        CAST(NULL AS DATETIME2(0)) AS read_at,
        CAST('post_comment' AS VARCHAR(20)) AS notification_type
    FROM community.Comments c
    INNER JOIN community.Posts p ON p.Id = c.PostId
    INNER JOIN AccessibleFamilies af ON af.FamilyId = p.FamilyId
    INNER JOIN core.Users commenter ON commenter.UserId = c.UserId
    INNER JOIN core.Users postOwner ON postOwner.UserId = p.UserId
    WHERE p.UserId = :actor OR EXISTS (SELECT 1 FROM core.Users u WHERE u.UserId = :actor AND u.Role = N'admin')

    UNION ALL

    -- 2C. Tương tác cộng đồng: Cảm xúc mới trên bài viết
    SELECT
        r.Id AS id,
        p.FamilyId AS family_id,
        CAST(NULL AS UNIQUEIDENTIFIER) AS event_id,
        CAST(CONCAT(reactor.FullName, N' đã tương tác cảm xúc với bài viết') AS NVARCHAR(200)) AS title,
        CAST(
            CONCAT(
                reactor.FullName, N' đã bày tỏ cảm xúc (', r.Type,
                N') vào bài viết: "', LEFT(p.Content, 150), N'"'
            ) AS NVARCHAR(600)
        ) AS body,
        CAST(r.CreatedAt AS DATETIME2(0)) AS created_at,
        CAST(NULL AS DATETIME2(0)) AS read_at,
        CAST('post_reaction' AS VARCHAR(20)) AS notification_type
    FROM community.Reactions r
    INNER JOIN community.Posts p ON p.Id = r.PostId
    INNER JOIN AccessibleFamilies af ON af.FamilyId = p.FamilyId
    INNER JOIN core.Users reactor ON reactor.UserId = r.UserId
    WHERE p.UserId = :actor OR EXISTS (SELECT 1 FROM core.Users u WHERE u.UserId = :actor AND u.Role = N'admin')

    UNION ALL

    -- 2D. Tương tác cộng đồng: Tư liệu di sản mới được đăng tải
    SELECT
        i.Id AS id,
        i.FamilyId AS family_id,
        CAST(NULL AS UNIQUEIDENTIFIER) AS event_id,
        CAST(CONCAT(N'Tư liệu di sản mới: ', i.Title) AS NVARCHAR(200)) AS title,
        CAST(
            CONCAT(
                creator.FullName, N' đã đăng tải tư liệu di sản (', i.Type, N'): "', i.Title, N'". ',
                ISNULL(i.Description, N'')
            ) AS NVARCHAR(600)
        ) AS body,
        CAST(i.CreatedAt AS DATETIME2(0)) AS created_at,
        CAST(NULL AS DATETIME2(0)) AS read_at,
        CAST('heritage_new' AS VARCHAR(20)) AS notification_type
    FROM heritage.Items i
    INNER JOIN AccessibleFamilies af ON af.FamilyId = i.FamilyId
    INNER JOIN core.Users creator ON creator.UserId = i.CreatedByUserId

    UNION ALL

    -- 3A. Quản trị & Phê duyệt: Yêu cầu xin gia nhập dòng họ (gửi Admin / Trưởng họ)
    SELECT
        v.Id AS id,
        targetM.FamilyId AS family_id,
        CAST(NULL AS UNIQUEIDENTIFIER) AS event_id,
        CAST(N'Yêu cầu xin gia nhập dòng họ chờ phê duyệt' AS NVARCHAR(200)) AS title,
        CAST(
            CONCAT(
                N'Tài khoản ', reqU.FullName, N' (', reqU.Email,
                N') xin xác minh liên kết với hồ sơ thành viên "', targetM.FullName,
                N'" thuộc ', af.FamilyName, N'. Vui lòng kiểm tra và phê duyệt.'
            ) AS NVARCHAR(600)
        ) AS body,
        CAST(v.CreatedAt AS DATETIME2(0)) AS created_at,
        CAST(NULL AS DATETIME2(0)) AS read_at,
        CAST('verify_request' AS VARCHAR(20)) AS notification_type
    FROM core.MemberVerifications v
    INNER JOIN genealogy.Members targetM ON targetM.Id = v.MemberId
    INNER JOIN AccessibleFamilies af ON af.FamilyId = targetM.FamilyId
    INNER JOIN core.Users reqU ON reqU.UserId = v.UserId
    WHERE v.Status = N'pending'
      AND EXISTS (
          SELECT 1 FROM core.Users u
          WHERE u.UserId = :actor AND u.Role IN (N'admin', N'family_head')
      )

    UNION ALL

    -- 3B. Quản trị & Phê duyệt: Yêu cầu gia nhập dòng họ đã được phê duyệt (chỉ hiển thị cho Admin / Trưởng họ)
    SELECT
        v.Id AS id,
        targetM.FamilyId AS family_id,
        CAST(NULL AS UNIQUEIDENTIFIER) AS event_id,
        CAST(N'Yêu cầu gia nhập dòng họ đã được phê duyệt' AS NVARCHAR(200)) AS title,
        CAST(
            CONCAT(
                N'Đã phê duyệt yêu cầu xác minh liên kết tài khoản ', reqU.FullName,
                N' với hồ sơ thành viên "', targetM.FullName,
                N'" tại dòng họ "', af.FamilyName, N'".'
            ) AS NVARCHAR(600)
        ) AS body,
        CAST(v.CreatedAt AS DATETIME2(0)) AS created_at,
        CAST(NULL AS DATETIME2(0)) AS read_at,
        CAST('verify_approved' AS VARCHAR(20)) AS notification_type
    FROM core.MemberVerifications v
    INNER JOIN genealogy.Members targetM ON targetM.Id = v.MemberId
    INNER JOIN AccessibleFamilies af ON af.FamilyId = targetM.FamilyId
    INNER JOIN core.Users reqU ON reqU.UserId = v.UserId
    WHERE v.Status = N'approved'
      AND EXISTS (
          SELECT 1 FROM core.Users u
          WHERE u.UserId = :actor AND u.Role IN (N'admin', N'family_head')
      )

    UNION ALL

    -- 4. Vinh danh thành tựu: Ghi nhận danh hiệu & thành tựu của các thành viên trong dòng họ
    SELECT
        h.Id AS id,
        m.FamilyId AS family_id,
        CAST(NULL AS UNIQUEIDENTIFIER) AS event_id,
        CAST(CONCAT(N'Vinh danh thành tựu: ', h.Title, N' — ', m.FullName) AS NVARCHAR(200)) AS title,
        CAST(
            CONCAT(
                N'Dòng họ ', af.FamilyName, N' vinh danh thành viên ', m.FullName,
                N' với danh hiệu "', h.Title, N'". ',
                CASE
                    WHEN CHARINDEX(N'[Minh chứng:', ISNULL(h.Description, N'')) > 0
                        THEN LTRIM(RTRIM(LEFT(h.Description, CHARINDEX(N'[Minh chứng:', h.Description) - 1)))
                    ELSE ISNULL(h.Description, N'')
                END
            ) AS NVARCHAR(600)
        ) AS body,
        CAST(h.CreatedAt AS DATETIME2(0)) AS created_at,
        CAST(NULL AS DATETIME2(0)) AS read_at,
        CAST('honor_achievement' AS VARCHAR(20)) AS notification_type
    FROM heritage.Honors h
    INNER JOIN genealogy.Members m ON m.Id = h.MemberId
    INNER JOIN AccessibleFamilies af ON af.FamilyId = m.FamilyId
)
SELECT
    id, family_id, event_id, title, body, created_at, read_at, notification_type
FROM FeedItems
ORDER BY created_at DESC, id DESC, notification_type ASC
"""


def _notification_sort_key(row: dict) -> tuple[float, str]:
    val = row.get("created_at")
    ts = 0.0
    if isinstance(val, datetime):
        ts = val.replace(tzinfo=None).timestamp()
    elif isinstance(val, str) and val:
        try:
            ts = datetime.fromisoformat(val.replace("Z", "+00:00")).replace(tzinfo=None).timestamp()
        except ValueError:
            ts = 0.0
    return (ts, str(row.get("id") or ""))


@router.get("")
def inbox(
    db: DB,
    actor: Actor,
    page: int = Query(default=1, ge=1),
    page_size: int = Query(default=20, ge=1, le=100),
    include_categories: bool = Query(default=False),
):
    def operation():
        params = dict(actor=actor.id, offset=(page - 1) * page_size, limit=page_size)
        has_notifications_table = (
            execute(db, "SELECT OBJECT_ID('community.Notifications', 'U')", {}).scalar() is not None
        )

        # Mặc định (Mobile & API tests): chỉ đọc từ bảng community.Notifications
        if not include_categories:
            if not has_notifications_table:
                return dict(items=[], total=0, unread=0, page=page, page_size=page_size)
            items = rows(
                db,
                f"""SELECT n.Id AS id,n.FamilyId AS family_id,n.EventId AS event_id,n.Title AS title,n.Body AS body,
                n.CreatedAt AS created_at,n.ReadAt AS read_at,n.NotificationType AS notification_type FROM community.Notifications n WHERE {ACCESS}
                ORDER BY n.CreatedAt DESC,n.Id OFFSET :offset ROWS FETCH NEXT :limit ROWS ONLY""",
                **params,
            )
            total = execute(db, f"SELECT COUNT(*) FROM community.Notifications n WHERE {ACCESS}", params).scalar_one()
            unread = execute(
                db,
                f"SELECT COUNT(*) FROM community.Notifications n WHERE {ACCESS} AND n.ReadAt IS NULL",
                params,
            ).scalar_one()
            return dict(items=items, total=total, unread=unread, page=page, page_size=page_size)

        # Bản Web (include_categories=True): kết hợp thông báo nhắc lịch trong hộp thư
        # cùng toàn bộ 4 nhóm thông báo hoạt động trực tiếp từ CSDL
        stored_items = []
        if has_notifications_table:
            has_type_col = (
                execute(db, "SELECT COL_LENGTH('community.Notifications', 'NotificationType')", {}).scalar()
                is not None
            )
            type_expr = "n.NotificationType" if has_type_col else "CAST('reminder' AS VARCHAR(20))"
            stored_items = rows(
                db,
                f"""SELECT n.Id AS id,n.FamilyId AS family_id,n.EventId AS event_id,n.Title AS title,n.Body AS body,
                n.CreatedAt AS created_at,n.ReadAt AS read_at,{type_expr} AS notification_type
                FROM community.Notifications n WHERE {ACCESS}
                AND CAST(n.Id AS CHAR(36)) NOT LIKE 'F0000008-%'
                ORDER BY n.CreatedAt DESC,n.Id""",
                actor=actor.id,
            )

        activity_items = rows(db, WEB_ACTIVITY_FEED_SQL, actor=actor.id)

        # Ghép danh sách không trùng lặp và sắp xếp thông báo mới nhất lên trên cùng
        combined = list(stored_items)
        seen_keys = {(str(r["id"]), str(r.get("notification_type") or "reminder")) for r in combined}
        for act in activity_items:
            key = (str(act["id"]), str(act.get("notification_type") or ""))
            if key not in seen_keys:
                seen_keys.add(key)
                combined.append(act)

        combined.sort(key=_notification_sort_key, reverse=True)

        total = len(combined)
        unread = sum(1 for r in combined if not r.get("read_at"))
        start = (page - 1) * page_size
        paged_items = combined[start : start + page_size]
        return dict(items=paged_items, total=total, unread=unread, page=page, page_size=page_size)

    return run(db, operation)


@router.get("/reminders")
def upcoming(db: DB, actor: Actor):
    return run(
        db,
        lambda: rows(
            db,
            """SELECT TOP(500) r.Id AS id,r.EventId AS event_id,r.ReminderTime AS reminder_time,e.Title AS title
        FROM community.EventReminders r JOIN community.Events e ON e.Id=r.EventId
        WHERE r.Status='pending' AND r.ReminderTime>SYSUTCDATETIME() AND (r.UserId=:actor OR r.UserId IS NULL)
        AND EXISTS(SELECT 1 FROM core.Users u WHERE u.UserId=:actor AND u.Role IN ('admin','family_head','member'))
        AND (EXISTS(SELECT 1 FROM core.Users u WHERE u.UserId=:actor AND u.Role='admin') OR
             EXISTS(SELECT 1 FROM genealogy.Members m WHERE m.UserId=:actor AND m.FamilyId=e.FamilyId))
        ORDER BY r.ReminderTime,r.Id""",
            actor=actor.id,
        ),
    )


@router.patch("/{identifier}/read", status_code=204)
def mark_read(identifier: UUID, db: DB, actor: Actor, web: bool = Query(default=False)):
    def operation():
        has_notifications_table = (
            execute(db, "SELECT OBJECT_ID('community.Notifications', 'U')", {}).scalar() is not None
        )
        if has_notifications_table:
            matched = rows(
                db,
                f"SELECT n.Id FROM community.Notifications n WHERE {ACCESS} AND n.Id=:id",
                actor=actor.id,
                id=identifier,
            )
            if matched:
                execute(
                    db,
                    "UPDATE community.Notifications SET ReadAt=COALESCE(ReadAt,SYSUTCDATETIME()) WHERE Id=:id AND UserId=:actor",
                    dict(id=identifier, actor=actor.id),
                ).close()
                return
        if not web:
            raise HTTPException(404, "Không tìm thấy thông báo.")

    run(db, operation, write=True)
