import { useState } from "react";
import { useQuery } from "@tanstack/react-query";
import { api } from "@/shared/api/client";
import { FamilyScope, fieldClass, buttonClass, Pager, QueryState } from "@/features/heritage/components/FamilyScope";
import { genealogyApi } from "@/features/genealogy/api/genealogyApi";

import { MemberHistoryPanel } from "@/features/genealogy/components/MemberHistoryPanel";

const GENDER_LABELS = { male: "Nam", female: "Nữ", other: "Khác" };

function computeAgeBuckets(items) {
  const currentYear = new Date().getFullYear();
  const buckets = [
    { label: "< 18 tuổi", count: 0 },
    { label: "18 – 35 tuổi", count: 0 },
    { label: "36 – 60 tuổi", count: 0 },
    { label: "> 60 tuổi", count: 0 },
    { label: "Chưa rõ năm sinh", count: 0 },
  ];
  for (const row of items || []) {
    if (!row.birth_date) {
      buckets[4].count += 1;
      continue;
    }
    const birthYear = Number(String(row.birth_date).slice(0, 4));
    if (Number.isNaN(birthYear) || birthYear <= 0) {
      buckets[4].count += 1;
      continue;
    }
    const age = currentYear - birthYear;
    if (age < 18) buckets[0].count += 1;
    else if (age <= 35) buckets[1].count += 1;
    else if (age <= 60) buckets[2].count += 1;
    else buckets[3].count += 1;
  }
  return buckets;
}

function computeGenderBuckets(items) {
  const total = (items || []).length || 1;
  const counts = { male: 0, female: 0, other: 0 };
  for (const row of items || []) {
    if (row.gender === "male") counts.male += 1;
    else if (row.gender === "female") counts.female += 1;
    else counts.other += 1;
  }
  return [
    { key: "male", label: "Nam", count: counts.male, percent: Math.round((counts.male / total) * 100) },
    { key: "female", label: "Nữ", count: counts.female, percent: Math.round((counts.female / total) * 100) },
    { key: "other", label: "Khác / Chưa rõ", count: counts.other, percent: Math.round((counts.other / total) * 100) },
  ];
}

function DirectoryWorkspace({ familyId, user }) {
  const [filters, setFilters] = useState({}), [page, setPage] = useState(1), [selected, setSelected] = useState(null);
  const query = useQuery({ queryKey: ["directory", user.id, familyId, filters, page], queryFn: async () => (await api.get("/directory", { params: { family_id: familyId, page, ...filters } })).data });
  const branches = useQuery({ queryKey: ["genealogy", user.id, familyId, "directory-branches"], queryFn: () => genealogyApi.branches(familyId) });
  if (selected) return <MemberHistoryPanel familyId={familyId} user={user} id={selected} onClose={() => setSelected(null)} />;

  const items = query.data?.items || [];
  const ageBuckets = computeAgeBuckets(items);
  const maxAgeCount = Math.max(1, ...ageBuckets.map((b) => b.count));
  const genderBuckets = computeGenderBuckets(items);

  function exportDirectoryCsv() {
    if (!items.length) return;
    const escape = (val) => `"${String(val ?? "").replace(/"/g, '""')}"`;
    const rows = [
      ["Họ và tên", "Giới tính", "Thế hệ", "Ngày sinh", "Nơi ở", "Chức vụ", "Đơn vị", "Học vấn"].map(escape).join(","),
      ...items.map((r) =>
        [
          r.name,
          GENDER_LABELS[r.gender] || "Chưa rõ",
          r.generation,
          r.birth_date || "",
          r.location || "",
          r.position || "",
          r.company || "",
          r.institution || "",
        ].map(escape).join(",")
      ),
    ];
    const blob = new Blob(["\uFEFF" + rows.join("\r\n")], { type: "text/csv;charset=utf-8" });
    const url = URL.createObjectURL(blob);
    const a = document.createElement("a");
    a.href = url;
    a.download = "danh-ba-nhan-khau-hoc.csv";
    document.body.appendChild(a);
    a.click();
    document.body.removeChild(a);
    setTimeout(() => URL.revokeObjectURL(url), 5000);
  }

  return <div className="space-y-5"><form className="grid gap-4 rounded-2xl border border-stone-200 bg-white p-5 sm:grid-cols-2 xl:grid-cols-3" onSubmit={(event) => { event.preventDefault(); setFilters(Object.fromEntries([...new FormData(event.currentTarget)].filter(([, value]) => value !== ""))); setPage(1); }}>
    {[["q", "Họ và tên"], ["occupation", "Nghề nghiệp / đơn vị"], ["education", "Trường / bằng cấp"], ["location", "Nơi ở"]].map(([name, label]) => <label className="text-sm font-medium" key={name}>{label}<input className={`${fieldClass} mt-2`} name={name} maxLength={name === "location" ? 300 : 200} defaultValue={filters[name] || ""} /></label>)}
    <label className="text-sm font-medium">Thế hệ<input className={`${fieldClass} mt-2`} name="generation" type="number" min={1} max={1000} defaultValue={filters.generation || ""} /></label>
    <label className="text-sm font-medium">Chi nhánh<select className={`${fieldClass} mt-2`} name="branch_id" defaultValue={filters.branch_id || ""}><option value="">Tất cả chi</option>{branches.data?.items.map((row) => <option key={row.id} value={row.id}>{row.name}</option>)}</select></label>
    <label className="flex items-center gap-2 text-sm"><input type="checkbox" name="current_job" value="true" defaultChecked={filters.current_job === "true"} />Chỉ công việc hiện tại</label><button className={`${buttonClass} justify-self-start`} type="submit">Tìm thành viên</button>
  </form><QueryState query={query} />
    {query.data && <>
      <div className="flex flex-wrap items-center justify-between gap-3">
        <p className="text-sm text-stone-600">{query.data.total} thành viên</p>
        {items.length > 0 && (
          <div className="flex flex-wrap gap-2">
            <button type="button" onClick={exportDirectoryCsv} className="rounded-xl border border-stone-300 bg-white px-3.5 py-2 text-xs font-semibold text-forest hover:bg-sage">
              Xuất CSV
            </button>
            <button type="button" onClick={() => window.print()} className="rounded-xl border border-stone-300 bg-white px-3.5 py-2 text-xs font-semibold text-forest hover:bg-sage">
              Xuất PDF
            </button>
          </div>
        )}
      </div>
      {items.length > 0 && (
        <div className="grid gap-4 lg:grid-cols-3">
          <section aria-label="Biểu đồ phân bố độ tuổi" className="rounded-2xl border border-stone-200 bg-white p-5 lg:col-span-2">
            <h3 className="text-sm font-semibold text-forest">Thống kê nhân khẩu học · Phân bố nhóm độ tuổi</h3>
            <div className="mt-3 grid gap-2 sm:grid-cols-5">
              {ageBuckets.map((b) => (
                <div key={b.label} className="rounded-xl bg-stone-50 p-3 text-xs">
                  <div className="flex items-center justify-between font-medium text-stone-700">
                    <span>{b.label}</span>
                    <span className="font-bold text-forest">{b.count}</span>
                  </div>
                  <div className="mt-2 h-2 w-full overflow-hidden rounded-full bg-stone-200">
                    <div
                      className="h-full rounded-full bg-forest"
                      style={{ width: `${Math.round((b.count / maxAgeCount) * 100)}%` }}
                    />
                  </div>
                </div>
              ))}
            </div>
          </section>
          <section aria-label="Biểu đồ tỷ lệ giới tính" className="rounded-2xl border border-stone-200 bg-white p-5">
            <h3 className="text-sm font-semibold text-forest">Tỷ lệ giới tính</h3>
            <div className="mt-3 space-y-2.5">
              {genderBuckets.map((g) => (
                <div key={g.key} className="rounded-xl bg-stone-50 p-2.5 text-xs">
                  <div className="flex items-center justify-between font-medium text-stone-700">
                    <span>{g.label}</span>
                    <span className="font-bold text-forest">{g.count} ({g.percent}%)</span>
                  </div>
                  <div className="mt-1.5 h-2 w-full overflow-hidden rounded-full bg-stone-200">
                    <div
                      className="h-full rounded-full bg-forest"
                      style={{ width: `${g.percent}%` }}
                    />
                  </div>
                </div>
              ))}
            </div>
          </section>
        </div>
      )}
      <div className="grid gap-4 md:grid-cols-2 xl:grid-cols-3">{query.data.items.map((row) => <button key={row.id} className="rounded-2xl border border-stone-200 bg-white p-5 text-left" onClick={() => setSelected(row.id)}><div className="flex items-center justify-between gap-2"><h2 className="font-semibold text-forest">{row.name}</h2>{row.gender && <span className="rounded-full bg-stone-100 px-2.5 py-0.5 text-xs font-medium text-stone-700">{GENDER_LABELS[row.gender] || row.gender}</span>}</div><p className="mt-2 text-sm">Thế hệ {row.generation} · {row.birth_date || "Chưa ghi ngày sinh"}</p><p className="mt-2 text-sm text-stone-600">{row.location || "Chưa ghi nơi ở"}</p><p className="mt-1 text-sm">{[row.position, row.company].filter(Boolean).join(" · ") || "Chưa ghi công việc"}</p><p className="mt-1 text-sm text-stone-600">{row.institution || "Chưa ghi học vấn"}</p></button>)}</div><Pager page={page} total={query.data.total} onChange={setPage} /></>}
  </div>;
}
export function Directory() { return <FamilyScope title="Danh bạ gia đình" description="Tìm người thân theo nơi ở, nghề nghiệp, học vấn và thế hệ.">{(familyId, user) => <DirectoryWorkspace key={familyId} familyId={familyId} user={user} />}</FamilyScope>; }
