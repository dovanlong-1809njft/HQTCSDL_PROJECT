import { useEffect, useState } from "react";
import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { Link } from "react-router-dom";
import { useAuth } from "@/features/auth/hooks/useAuth";
import { api, getApiErrorMessage } from "@/shared/api/client";
import { buttonClass, Pager, QueryState } from "@/features/heritage/components/FamilyScope";
import { dateTime } from "@/shared/dates";

const STORAGE_READ_KEY = "familyconnect.web_read_notifications";
const READ_SYNC_EVENT = "familyconnect:notifications-read";

function loadLocalReadMap() {
  try {
    return JSON.parse(localStorage.getItem(STORAGE_READ_KEY) || "{}");
  } catch {
    return {};
  }
}

function saveLocalReadMap(next) {
  try {
    localStorage.setItem(STORAGE_READ_KEY, JSON.stringify(next));
  } catch {
    // ignore storage quota errors
  }
  window.dispatchEvent(new Event(READ_SYNC_EVENT));
}

function useLocalReadState() {
  const [localRead, setLocalRead] = useState(loadLocalReadMap);
  useEffect(() => {
    const sync = () => setLocalRead(loadLocalReadMap());
    window.addEventListener(READ_SYNC_EVENT, sync);
    window.addEventListener("storage", sync);
    return () => {
      window.removeEventListener(READ_SYNC_EVENT, sync);
      window.removeEventListener("storage", sync);
    };
  }, []);
  return [localRead, setLocalRead];
}

export function itemKey(row) {
  return `${row.id}_${row.notification_type || "reminder"}`;
}

export function isNotificationRead(row, localRead) {
  if (!row) return true;
  if (row.read_at || localRead?.[itemKey(row)]) return true;
  const maxSeen = Number(localRead?.__maxSeenTs || 0);
  if (maxSeen > 0 && row.created_at) {
    const ts = new Date(row.created_at).getTime();
    if (!Number.isNaN(ts) && ts < maxSeen) return true;
  }
  return false;
}

export function sortNotificationsNewestFirst(items) {
  return [...(items || [])].sort((a, b) => {
    const ta = a?.created_at ? new Date(a.created_at).getTime() : 0;
    const tb = b?.created_at ? new Date(b.created_at).getTime() : 0;
    if (tb !== ta) return tb - ta;
    return String(b?.id || "").localeCompare(String(a?.id || ""));
  });
}

export function useUnreadNotifications() {
  const { user } = useAuth();
  const [localRead] = useLocalReadState();
  const query = useQuery({
    queryKey: ["notifications", "badge", user?.id],
    queryFn: async () => {
      const res = await api.get("/notifications", {
        params: { page: 1, include_categories: true },
        validateStatus: () => true,
      });
      if (res.status !== 200 || !res.data || !Array.isArray(res.data.items)) {
        return { items: [], total: 0, unread: 0, page: 1, page_size: 20 };
      }
      return res.data;
    },
    enabled: Boolean(user?.id),
    refetchInterval: 10000,
    retry: false,
  });

  const sorted = sortNotificationsNewestFirst(query.data?.items || []);
  const unreadCount = sorted.filter((row) => !isNotificationRead(row, localRead)).length;
  return { unreadCount, hasUnread: unreadCount > 0 };
}

const CATEGORY_TABS = [
  { id: "all", label: "Tất cả", types: null },
  {
    id: "events",
    label: "Nhắc lịch sự kiện & Ngày giỗ",
    types: ["reminder", "event_new", "event_start", "event_upcoming", "event_ended", "birthday"],
  },
  {
    id: "community",
    label: "Tương tác cộng đồng",
    types: ["new_post", "post_comment", "post_reaction", "heritage_new"],
  },
  {
    id: "approval",
    label: "Quản trị & Phê duyệt",
    types: ["verify_request", "verify_approved"],
    roles: ["admin", "family_head"],
  },
  {
    id: "honors",
    label: "Vinh danh thành tựu",
    types: ["honor_achievement", "genealogy_update"],
  },
];

const TYPE_LABELS = {
  reminder: "Nhắc lịch",
  event_new: "Nhắc lịch sự kiện · Có sự kiện mới",
  event_start: "Nhắc lịch sự kiện · Sự kiện bắt đầu",
  event_upcoming: "Nhắc lịch sự kiện & Ngày giỗ",
  event_ended: "Sự kiện đã kết thúc",
  birthday: "Nhắc lịch · Sinh nhật thành viên",
  new_post: "Tương tác cộng đồng · Bài viết mới",
  post_comment: "Tương tác cộng đồng · Bình luận bài viết",
  post_reaction: "Tương tác cộng đồng · Cảm xúc bài viết",
  heritage_new: "Tương tác cộng đồng · Tư liệu di sản mới",
  verify_request: "Quản trị & Phê duyệt · Xin gia nhập dòng họ",
  verify_approved: "Quản trị & Phê duyệt · Đã duyệt yêu cầu",
  honor_achievement: "Vinh danh thành tựu · Danh hiệu mới",
  genealogy_update: "Vinh danh thành tựu · Danh hiệu gia tộc",
};

function renderActionLink(row, isRead, onMarkRead) {
  const type = row.notification_type || "reminder";
  const handleClick = () => {
    if (!isRead) onMarkRead(row);
  };

  if (
    type === "reminder" ||
    type === "event_new" ||
    type === "event_start" ||
    type === "event_ended" ||
    type === "event_upcoming"
  ) {
    return row.event_id ? (
      <Link
        className="font-semibold text-forest underline"
        to={`/events?family=${row.family_id}&event=${row.event_id}`}
        onClick={handleClick}
      >
        Xem sự kiện
      </Link>
    ) : (
      <span className="text-stone-600">Sự kiện đã được xóa.</span>
    );
  }

  if (type === "birthday") {
    return (
      <Link className="font-semibold text-forest underline" to="/directory" onClick={handleClick}>
        Xem danh bạ thành viên
      </Link>
    );
  }

  if (type === "new_post" || type === "post_comment" || type === "post_reaction") {
    return (
      <Link className="font-semibold text-forest underline" to="/community" onClick={handleClick}>
        Xem bảng tin gia đình
      </Link>
    );
  }

  if (type === "heritage_new") {
    return (
      <Link className="font-semibold text-forest underline" to="/heritage" onClick={handleClick}>
        Xem tư liệu di sản
      </Link>
    );
  }

  if (type === "verify_request") {
    return (
      <Link
        className="font-semibold text-forest underline"
        to="/member-approval"
        onClick={handleClick}
      >
        Duyệt yêu cầu thành viên
      </Link>
    );
  }

  if (type === "verify_approved") {
    return (
      <Link className="font-semibold text-forest underline" to="/profile" onClick={handleClick}>
        Xem hồ sơ cá nhân
      </Link>
    );
  }

  if (type === "honor_achievement" || type === "genealogy_update") {
    return (
      <Link className="font-semibold text-forest underline" to="/heritage" onClick={handleClick}>
        Xem vinh danh thành tựu
      </Link>
    );
  }

  return null;
}

export function Notifications() {
  const { user } = useAuth();
  const isManager = ["admin", "family_head"].includes(user?.role);
  const visibleTabs = CATEGORY_TABS.filter((t) => !t.roles || t.roles.includes(user?.role));
  const cache = useQueryClient();
  const [page, setPage] = useState(1);
  const [activeCategory, setActiveCategory] = useState("all");
  const [localRead, setLocalRead] = useLocalReadState();

  const query = useQuery({
    queryKey: ["notifications", user.id, page],
    queryFn: async () =>
      (await api.get("/notifications", { params: { page, include_categories: true } })).data,
    refetchInterval: 15000,
  });

  const read = useMutation({
    mutationFn: (row) =>
      api.patch(`/notifications/${row.id}/read`, null, { params: { web: true } }),
    onSuccess: (_, row) => {
      const next = { ...localRead, [itemKey(row)]: new Date().toISOString() };
      setLocalRead(next);
      saveLocalReadMap(next);
      cache.invalidateQueries({ queryKey: ["notifications"] });
    },
  });

  const sortedRawItems = sortNotificationsNewestFirst(query.data?.items || []).filter(
    (row) =>
      isManager || !["verify_request", "verify_approved"].includes(row.notification_type)
  );
  const enrichedItems = sortedRawItems.map((row) => ({
    ...row,
    effectiveReadAt: isNotificationRead(row, localRead)
      ? row.read_at || localRead[itemKey(row)] || "read"
      : null,
  }));

  const activeTabObj = visibleTabs.find((t) => t.id === activeCategory) || visibleTabs[0];
  const filteredItems = activeTabObj.types
    ? enrichedItems.filter((item) =>
        activeTabObj.types.includes(item.notification_type || "reminder")
      )
    : enrichedItems;

  const unreadCount = query.data
    ? enrichedItems.filter((item) => !item.effectiveReadAt).length
    : 0;

  function markAllAsRead() {
    const nowIso = new Date().toISOString();
    const next = { ...localRead };
    let maxTs = Number(next.__maxSeenTs || 0);
    for (const item of enrichedItems) {
      next[itemKey(item)] = nowIso;
      if (item.created_at) {
        const ts = new Date(item.created_at).getTime();
        if (!Number.isNaN(ts) && ts > maxTs) maxTs = ts;
      }
      if (!item.read_at && (!item.notification_type || item.notification_type === "reminder")) {
        api.patch(`/notifications/${item.id}/read`, null, { params: { web: true } }).catch(() => {});
      }
    }
    if (maxTs > 0) next.__maxSeenTs = maxTs;
    setLocalRead(next);
    saveLocalReadMap(next);
    cache.invalidateQueries({ queryKey: ["notifications"] });
  }

  return (
    <section className="max-w-4xl space-y-5">
      <header className="flex flex-wrap items-start justify-between gap-3">
        <div>
          <h1 className="flex items-center gap-2 text-2xl font-bold text-forest">
            <span>Thông báo</span>
            {unreadCount > 0 && (
              <span
                aria-hidden="true"
                title="Có thông báo mới chưa đọc"
                className="inline-block h-3 w-3 shrink-0 rounded-full bg-red-500 ring-2 ring-red-100"
              />
            )}
          </h1>
          <p className="mt-2 text-sm text-stone-600">
            Nhắc lịch và thông báo dành cho bạn.
            {query.data ? ` ${unreadCount} chưa đọc.` : ""}
          </p>
        </div>
        <div className="flex flex-wrap items-center gap-2">
          {unreadCount > 1 && (
            <button
              type="button"
              onClick={markAllAsRead}
              className="rounded-xl border border-stone-300 bg-white px-4 py-2 text-sm font-semibold text-forest hover:bg-sage"
            >
              Đánh dấu tất cả đã đọc
            </button>
          )}
          <button className={buttonClass} onClick={() => query.refetch()}>
            Tải lại
          </button>
        </div>
      </header>

      <div className="flex flex-wrap gap-2">
        {visibleTabs.map((tab) => {
          const tabHasUnread = enrichedItems.some(
            (item) =>
              !item.effectiveReadAt &&
              (!tab.types || tab.types.includes(item.notification_type || "reminder"))
          );
          return (
            <button
              key={tab.id}
              type="button"
              onClick={() => setActiveCategory(tab.id)}
              className={`inline-flex items-center gap-1.5 rounded-xl px-3.5 py-2 text-xs font-semibold transition ${
                activeCategory === tab.id
                  ? "bg-forest text-white"
                  : "border border-stone-200 bg-white text-forest hover:bg-sage"
              }`}
            >
              <span>{tab.label}</span>
              {tabHasUnread && (
                <span
                  aria-hidden="true"
                  className="inline-block h-2 w-2 shrink-0 rounded-full bg-red-500"
                />
              )}
            </button>
          );
        })}
      </div>

      <QueryState query={query} />
      {query.data && !filteredItems.length && (
        <p className="rounded-xl bg-white p-5">Chưa có thông báo.</p>
      )}
      {filteredItems.map((row) => {
        const isRead = Boolean(row.effectiveReadAt);
        return (
          <article
            key={itemKey(row)}
            className={`space-y-3 rounded-2xl border p-5 ${
              isRead ? "border-stone-200 bg-white" : "border-leaf bg-sage"
            }`}
          >
            <p className="flex items-center gap-2 text-xs font-semibold text-leaf">
              {!isRead && (
                <span
                  aria-hidden="true"
                  title="Thông báo mới chưa đọc"
                  className="inline-block h-2.5 w-2.5 shrink-0 rounded-full bg-red-500 ring-2 ring-red-100"
                />
              )}
              <span>{TYPE_LABELS[row.notification_type] || "Nhắc lịch"}</span>
            </p>
            <h2 className="font-semibold text-forest">{row.title}</h2>
            <p className="text-sm">{row.body}</p>
            <p className="text-xs text-stone-600">{dateTime(row.created_at)}</p>
            <div className="flex flex-wrap gap-4 text-sm">
              {renderActionLink(row, isRead, (r) => read.mutate(r))}
              {!isRead && (
                <button disabled={read.isPending} onClick={() => read.mutate(row)}>
                  Đánh dấu đã đọc
                </button>
              )}
            </div>
          </article>
        );
      })}
      {read.isError && <p role="alert" className="text-red-700">{getApiErrorMessage(read.error)}</p>}
      {query.data && (
        <Pager page={page} total={query.data.total} pageSize={20} onChange={setPage} />
      )}
    </section>
  );
}
