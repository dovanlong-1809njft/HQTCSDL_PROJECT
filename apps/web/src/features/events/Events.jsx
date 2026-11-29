import { useState, useEffect } from "react";
import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { useSearchParams } from "react-router-dom";
import { api, getApiErrorMessage } from "@/shared/api/client";
import {
  FamilyScope,
  buttonClass,
  fieldClass,
  Pager,
  QueryState,
} from "@/features/heritage/components/FamilyScope";
import { genealogyApi } from "@/features/genealogy/api/genealogyApi";
import { MemberPicker } from "@/features/genealogy/components/Relationships";
import { dateTime, localInput, utcDate } from "@/shared/dates";
import { MediaGallery } from "@/shared/components/MediaGallery";
import { safeMedia } from "@/shared/media.mjs";
import { ImageUploadPicker, useImageUploads } from "@/features/community/ImageUploadPicker";

const rsvpLabels = {
  Pending: "Chờ phản hồi",
  Going: "Tham dự",
  Maybe: "Có thể",
  Declined: "Không tham dự",
};

function EventTiming({ row }) {
  const [now, setNow] = useState(Date.now());
  useEffect(() => {
    const timer = setInterval(() => setNow(Date.now()), 15000);
    return () => clearInterval(timer);
  }, []);
  const start = utcDate(row.event_date).getTime();
  const end = row.end_date ? utcDate(row.end_date).getTime() : null;
  const status =
    now < start
      ? "Sắp diễn ra"
      : end === null
        ? "Chưa xác định kết thúc"
        : now < end
          ? "Đang diễn ra"
          : "Đã kết thúc";
  return (
    <div className="mt-2 text-sm">
      <p>Bắt đầu: {dateTime(row.event_date)}</p>
      <p>Kết thúc: {row.end_date ? dateTime(row.end_date) : "Chưa xác định"}</p>
      <p className="font-semibold text-forest">{status}</p>
    </div>
  );
}

function EventForm({ familyId, row, onSaved, onCancel }) {
  const [error, setError] = useState("");
  const save = useMutation({
    mutationFn: (body) =>
      row
        ? api.put(`/events/${row.event_id}`, body)
        : api.post("/events", { ...body, family_id: familyId }),
    onSuccess: onSaved,
  });
  return (
    <form
      className="space-y-4 rounded-2xl border border-stone-200 bg-white p-5"
      onSubmit={(event) => {
        event.preventDefault();
        const values = new FormData(event.currentTarget);
        const end = values.get("end_date");
        const start = values.get("event_date");
        if (end && new Date(end) <= new Date(start)) {
          setError("Kết thúc phải sau bắt đầu.");
          return;
        }
        setError("");
        save.mutate({
          end_date: end ? new Date(end).toISOString() : null,
          title: values.get("title"),
          event_date: new Date(values.get("event_date")).toISOString(),
          location: values.get("location") || null,
        });
      }}
    >
      <h2 className="text-lg font-semibold text-forest">
        {row ? "Sửa sự kiện" : "Tạo sự kiện"}
      </h2>
      <label className="block text-sm">
        Tên sự kiện
        <input
          className={`${fieldClass} mt-2`}
          name="title"
          required
          maxLength={200}
          defaultValue={row?.title || ""}
        />
      </label>
      <div className="grid gap-4 sm:grid-cols-2">
        <label className="block text-sm">
          Thời gian (giờ trên thiết bị)
          <input
            className={`${fieldClass} mt-2`}
            name="event_date"
            type="datetime-local"
            required
            defaultValue={row ? localInput(row.event_date) : ""}
          />
        </label>
        <label className="block text-sm">
          Thời gian kết thúc (giờ trên thiết bị)
          <input
            className={`${fieldClass} mt-2`}
            name="end_date"
            type="datetime-local"
            defaultValue={row?.end_date ? localInput(row.end_date) : ""}
          />
        </label>
        <label className="block text-sm">
          Địa điểm
          <input
            className={`${fieldClass} mt-2`}
            name="location"
            required
            maxLength={500}
            defaultValue={row?.location || ""}
          />
        </label>
      </div>
      {error && (
        <p role="alert" className="text-red-700">
          {error}
        </p>
      )}
      {save.isError && (
        <p role="alert" className="text-red-700">
          {getApiErrorMessage(save.error)}
        </p>
      )}
      <div className="flex gap-3">
        <button className={buttonClass} disabled={save.isPending}>
          Lưu sự kiện
        </button>
        <button type="button" onClick={onCancel}>
          Hủy
        </button>
      </div>
    </form>
  );
}

function EventDetail({ id, familyId, user, onClose, onEdit }) {
  const cache = useQueryClient();
  const [partPage, setPartPage] = useState(1);
  const [galleryPage, setGalleryPage] = useState(1);
  const [invitee, setInvitee] = useState(null);
  const uploads = useImageUploads(familyId, { allowVideo: false, maxFiles: 10 });
  const manager = ["admin", "family_head"].includes(user.role);
  const query = useQuery({
    queryKey: ["events", user.id, id],
    queryFn: async () => (await api.get(`/events/${id}`)).data,
  });
  const profile = useQuery({
    queryKey: ["genealogy", user.id, "profile"],
    queryFn: genealogyApi.profile,
  });
  const participants = useQuery({
    queryKey: ["events", user.id, id, "participants", partPage],
    queryFn: async () =>
      (
        await api.get(`/events/${id}/participants`, {
          params: { page: partPage, page_size: 20 },
        })
      ).data,
  });
  const gallery = useQuery({
    queryKey: ["events", user.id, id, "gallery", galleryPage],
    queryFn: async () =>
      (
        await api.get(`/events/${id}/gallery`, {
          params: { page: galleryPage, page_size: 12 },
        })
      ).data,
  });
  const reminders = useQuery({
    queryKey: ["events", user.id, id, "reminders"],
    queryFn: async () => (await api.get(`/events/${id}/reminders`)).data,
  });
  const changed = () => {
    cache.invalidateQueries({ queryKey: ["events"] });
    cache.invalidateQueries({ queryKey: ["notifications"] });
  };
  const write = useMutation({
    mutationFn: (operation) => operation(),
    onSuccess: changed,
  });
  const ownId =
    profile.data?.member?.family_id === query.data?.family_id
      ? profile.data?.member?.id
      : null;

  return (
    <section className="space-y-5 rounded-2xl border border-stone-200 bg-white p-5">
      <button className="text-sm text-forest underline" onClick={onClose}>
        ← Về lịch
      </button>
      <QueryState query={query} />
      {query.data && (
        <>
          <div className="flex flex-wrap items-start justify-between gap-3">
            <div>
              <h2 className="text-xl font-semibold text-forest">{query.data.title}</h2>
              <p className="mt-2 text-sm">{query.data.location || "Chưa ghi địa điểm"}</p>
              <EventTiming row={query.data} />
            </div>
            {manager && (
              <div className="flex gap-4 text-sm">
                <button className="underline" onClick={() => onEdit(query.data)}>
                  Sửa sự kiện
                </button>
                <button
                  className="text-red-700"
                  disabled={write.isPending}
                  onClick={() => {
                    if (
                      window.confirm("Xóa sự kiện và toàn bộ RSVP, ảnh, nhắc lịch liên quan?")
                    )
                      write.mutate(() => api.delete(`/events/${id}`), {
                        onSuccess: onClose,
                      });
                  }}
                >
                  Xóa sự kiện
                </button>
              </div>
            )}
          </div>

          <section className="space-y-3 border-t border-stone-200 pt-4">
            <h3 className="font-semibold text-forest">Phản hồi tham dự</h3>
            <QueryState query={profile} />
            {!ownId && profile.isSuccess && (
              <p className="text-sm text-stone-600">
                Cần liên kết hồ sơ của bạn trong gia đình này để phản hồi.
              </p>
            )}
            <div className="flex flex-wrap gap-3">
              {Object.entries(rsvpLabels)
                .filter(([key]) => key !== "Pending")
                .map(([key, label]) => (
                  <button
                    key={key}
                    className={`${buttonClass} ${
                      query.data.my_rsvp === key ? "ring-2 ring-leaf ring-offset-2" : ""
                    }`}
                    aria-pressed={query.data.my_rsvp === key}
                    disabled={!ownId || write.isPending}
                    onClick={() =>
                      write.mutate(() =>
                        api.put(`/events/${id}/rsvp`, {
                          member_id: ownId,
                          rsvp_status: key,
                        })
                      )
                    }
                  >
                    {label}
                  </button>
                ))}
            </div>
          </section>

          <section className="space-y-3 border-t border-stone-200 pt-4">
            <h3 className="font-semibold text-forest">Người tham gia</h3>
            <QueryState query={participants} />
            {participants.data && (
              <>
                <div className="flex flex-wrap gap-3 text-sm">
                  {Object.entries(rsvpLabels).map(([key, label]) => (
                    <span key={key}>
                      {label}: {participants.data.counts[key] || 0}
                    </span>
                  ))}
                </div>
                <ul className="divide-y divide-stone-200">
                  {participants.data.items.map((row) => (
                    <li
                      key={row.member_id}
                      className="flex flex-wrap items-center justify-between gap-3 py-3 text-sm"
                    >
                      <div>
                        <p className="font-medium">{row.name}</p>
                        <p className="text-stone-600">{row.branch_name || "Chưa phân chi"}</p>
                      </div>
                      {manager ? (
                        <select
                          className={`${fieldClass} max-w-48`}
                          aria-label={`Trạng thái của ${row.name}`}
                          value={row.rsvp_status}
                          disabled={write.isPending}
                          onChange={(event) => {
                            const rsvp_status = event.target.value;
                            write.mutate(() =>
                              api.put(`/events/${id}/participants/${row.member_id}`, {
                                member_id: row.member_id,
                                rsvp_status,
                              })
                            );
                          }}
                        >
                          {Object.entries(rsvpLabels).map(([key, label]) => (
                            <option key={key} value={key}>
                              {label}
                            </option>
                          ))}
                        </select>
                      ) : (
                        <span>{rsvpLabels[row.rsvp_status]}</span>
                      )}
                    </li>
                  ))}
                </ul>
                <Pager
                  page={partPage}
                  total={participants.data.total}
                  pageSize={20}
                  onChange={setPartPage}
                />
              </>
            )}
            {manager && (
              <form
                className="space-y-3 rounded-xl bg-stone-50 p-3"
                onSubmit={(event) => {
                  event.preventDefault();
                  const memberId = invitee?.id;
                  if (!memberId) return;
                  write.mutate(() =>
                    api.put(`/events/${id}/participants/${memberId}`, {
                      member_id: memberId,
                      rsvp_status: "Pending",
                    })
                  );
                }}
              >
                <MemberPicker
                  label="Thành viên được mời"
                  familyId={familyId}
                  value={invitee}
                  onChange={setInvitee}
                />
                <button
                  className={buttonClass}
                  disabled={write.isPending || !invitee}
                >
                  Thêm lời mời
                </button>
              </form>
            )}
          </section>

          <section className="space-y-3 border-t border-stone-200 pt-4">
            <h3 className="font-semibold text-forest">Ảnh sự kiện</h3>
            <QueryState query={gallery} />
            <div className="grid gap-3 sm:grid-cols-2 lg:grid-cols-3">
              {gallery.data?.map((row) => (
                <div key={row.id} className="space-y-2">
                  {safeMedia(row.media_url) ? (
                    row.media_url.startsWith("/media/uploads/") ? (
                      <MediaGallery urls={[row.media_url]} title="Ảnh sự kiện" />
                    ) : (
                      <a href={row.media_url} target="_blank" rel="noreferrer">
                        <img
                          alt="Ảnh sự kiện"
                          src={row.media_url}
                          className="h-48 w-full rounded-xl object-cover"
                          loading="lazy"
                        />
                      </a>
                    )
                  ) : null}
                  {(manager || row.uploaded_by === user.id) && (
                    <button
                      className="text-sm text-red-700"
                      disabled={write.isPending}
                      onClick={() => {
                        if (window.confirm("Xóa ảnh khỏi sự kiện?"))
                          write.mutate(() =>
                            api.delete(`/events/${id}/gallery/${row.id}`)
                          );
                      }}
                    >
                      Xóa ảnh
                    </button>
                  )}
                </div>
              ))}
            </div>
            <div className="flex gap-3">
              <button
                className={buttonClass}
                disabled={galleryPage === 1}
                onClick={() => setGalleryPage((p) => p - 1)}
              >
                Ảnh trước
              </button>
              <button
                className={buttonClass}
                disabled={!gallery.data || gallery.data.length < 12}
                onClick={() => setGalleryPage((p) => p + 1)}
              >
                Ảnh tiếp
              </button>
            </div>

            <ImageUploadPicker
              uploads={uploads}
              urlCount={0}
              disabled={write.isPending}
            />
            {!!uploads.files.length && (
              <div>
                <button
                  type="button"
                  className={buttonClass}
                  disabled={write.isPending}
                  onClick={() =>
                    write.mutate(async () => {
                      const urls = await uploads.upload();
                      for (const media_url of urls) {
                        await api.post(`/events/${id}/gallery`, { media_url });
                      }
                      uploads.clear();
                    })
                  }
                >
                  Tải ảnh đã chọn lên sự kiện
                </button>
              </div>
            )}

            <form
              className="flex flex-wrap items-end gap-3"
              onSubmit={(event) => {
                event.preventDefault();
                const form = event.currentTarget;
                const media_url = new FormData(form).get("media_url");
                write.mutate(() => api.post(`/events/${id}/gallery`, { media_url }), {
                  onSuccess: () => form.reset(),
                });
              }}
            >
              <label className="min-w-0 flex-1 text-sm">
                URL ảnh
                <input
                  className={`${fieldClass} mt-2`}
                  name="media_url"
                  required
                  maxLength={2048}
                  placeholder="https://... hoặc /media/events/..."
                />
              </label>
              <button className={buttonClass} disabled={write.isPending}>
                Thêm ảnh
              </button>
            </form>
          </section>

          <section className="space-y-3 border-t border-stone-200 pt-4">
            <h3 className="font-semibold text-forest">Nhắc lịch</h3>
            <QueryState query={reminders} />
            <ul className="divide-y divide-stone-200">
              {reminders.data?.map((row) => (
                <li
                  className="flex flex-wrap items-center justify-between gap-3 py-3 text-sm"
                  key={row.id}
                >
                  <span>
                    {dateTime(row.reminder_time)} ·{" "}
                    {row.user_id ? "Cá nhân" : "Cả gia đình"} ·{" "}
                    {
                      {
                        pending: "Chờ đến giờ",
                        sent: "Đã vào hộp thư",
                        failed: "Gửi lỗi",
                        cancelled: "Đã hủy",
                      }[row.status]
                    }
                  </span>
                  {row.status === "pending" &&
                    (manager || row.user_id === user.id) && (
                      <button
                        className="text-red-700"
                        disabled={write.isPending}
                        onClick={() =>
                          write.mutate(() =>
                            api.delete(`/events/${id}/reminders/${row.id}`)
                          )
                        }
                      >
                        Hủy nhắc
                      </button>
                    )}
                </li>
              ))}
            </ul>
            <form
              className="flex flex-wrap items-end gap-4"
              onSubmit={(event) => {
                event.preventDefault();
                const values = new FormData(event.currentTarget);
                const reminder_time = new Date(values.get("time")).toISOString();
                const for_family = values.get("for_family") === "on";
                write.mutate(() =>
                  api.post(`/events/${id}/reminders`, { reminder_time, for_family })
                );
              }}
            >
              <label className="text-sm">
                Thời gian nhắc (giờ trên thiết bị)
                <input
                  className={`${fieldClass} mt-2`}
                  type="datetime-local"
                  name="time"
                  required
                  max={localInput(query.data.event_date)}
                />
              </label>
              {manager && (
                <label className="flex items-center gap-2 text-sm">
                  <input type="checkbox" name="for_family" />
                  Nhắc cả gia đình
                </label>
              )}
              <button className={buttonClass} disabled={write.isPending}>
                Đặt nhắc lịch
              </button>
            </form>
          </section>
        </>
      )}
      {write.isError && (
        <p role="alert" className="text-red-700">
          {getApiErrorMessage(write.error)}
        </p>
      )}
      {write.isSuccess && (
        <p role="status" className="text-sm text-forest">
          Đã cập nhật sự kiện.
        </p>
      )}
    </section>
  );
}

function CalendarWorkspace({ familyId, user, initialEvent }) {
  const cache = useQueryClient();
  const [month, setMonth] = useState(() => {
    const d = new Date();
    return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, "0")}`;
  });
  const [selected, setSelected] = useState(initialEvent || null);
  const [editor, setEditor] = useState(null);
  const [year, number] = month.split("-").map(Number);
  const query = useQuery({
    queryKey: ["events", user.id, familyId, month],
    queryFn: async () =>
      (
        await api.get("/events", {
          params: {
            family_id: familyId,
            year,
            month: number,
            tz_offset: -new Date(year, number - 1, 1).getTimezoneOffset(),
          },
        })
      ).data,
  });
  const manager = ["admin", "family_head"].includes(user.role);
  if (editor)
    return (
      <EventForm
        key={editor.event_id || "new"}
        familyId={familyId}
        row={editor.event_id ? editor : null}
        onCancel={() => setEditor(null)}
        onSaved={() => {
          setEditor(null);
          cache.invalidateQueries({ queryKey: ["events"] });
          cache.invalidateQueries({ queryKey: ["notifications"] });
        }}
      />
    );
  if (selected)
    return (
      <EventDetail
        key={selected}
        id={selected}
        familyId={familyId}
        user={user}
        onClose={() => {
          setSelected(null);
          cache.invalidateQueries({ queryKey: ["events"] });
        }}
        onEdit={setEditor}
      />
    );
  return (
    <div className="space-y-5">
      <div className="flex flex-wrap items-end justify-between gap-4">
        <label className="text-sm font-medium">
          Tháng sự kiện
          <input
            className={`${fieldClass} mt-2`}
            type="month"
            value={month}
            required
            min="1900-01"
            max="2200-12"
            onChange={(event) => {
              if (event.target.value) setMonth(event.target.value);
            }}
          />
        </label>
        {manager && (
          <button className={buttonClass} onClick={() => setEditor({})}>
            Tạo sự kiện
          </button>
        )}
      </div>
      <QueryState query={query} />
      {query.data && !query.data.length && (
        <p className="rounded-xl bg-white p-5">Không có sự kiện trong tháng này.</p>
      )}
      <div className="grid gap-4 md:grid-cols-2 xl:grid-cols-3">
        {query.data?.map((row) => (
          <button
            key={row.event_id}
            className="rounded-2xl border border-stone-200 bg-white p-5 text-left"
            onClick={() => setSelected(row.event_id)}
          >
            <p className="text-sm font-medium text-stone-600">
              {utcDate(row.event_date).toLocaleDateString("vi-VN", {
                weekday: "long",
                day: "numeric",
                month: "long",
              })}
            </p>
            <h2 className="mt-3 font-semibold text-forest">{row.title}</h2>
            <EventTiming row={row} />
            <p className="mt-2 text-sm text-stone-600">
              {row.location || "Chưa ghi địa điểm"} · {row.going_count} người tham dự
            </p>
          </button>
        ))}
      </div>
    </div>
  );
}

export function Events() {
  const [params] = useSearchParams();
  return (
    <FamilyScope
      title="Lịch gia đình"
      description="Theo dõi lịch hẹn, phản hồi tham dự và đặt nhắc trước sự kiện."
      initialFamilyId={params.get("family") || ""}
    >
      {(familyId, user) => (
        <CalendarWorkspace
          key={familyId}
          familyId={familyId}
          user={user}
          initialEvent={
            !params.get("family") || params.get("family") === familyId
              ? params.get("event")
              : null
          }
        />
      )}
    </FamilyScope>
  );
}
