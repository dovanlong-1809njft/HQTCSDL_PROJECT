import { useMemo, useState } from "react";
import { useQuery } from "@tanstack/react-query";
import ReactFlow, { Background, Controls, MiniMap } from "reactflow";
import "reactflow/dist/style.css";
import { heritageApi } from "@/features/heritage/api/heritageApi";
import { genealogyApi } from "@/features/genealogy/api/genealogyApi";
import {
  FamilyScope,
  QueryState,
  fieldClass,
} from "@/features/heritage/components/FamilyScope";
import { layoutTree } from "../layout.mjs";
import { Relationships } from "@/features/genealogy/components/Relationships";

function ancestorLabel(depth) {
  return (
    {
      1: "Đời trên 1 · Cha / Mẹ",
      2: "Đời trên 2 · Ông / Bà",
      3: "Đời trên 3 · Cụ (Cố)",
      4: "Đời trên 4 · Kỵ (Sơ)",
    }[depth] || `Đời trên ${depth}`
  );
}

function descendantLabel(depth) {
  return (
    {
      1: "Đời dưới 1 · Con",
      2: "Đời dưới 2 · Cháu",
      3: "Đời dưới 3 · Chắt",
      4: "Đời dưới 4 · Chút",
    }[depth] || `Đời dưới ${depth}`
  );
}

function normalizeRows(list = []) {
  return list.map((row) => ({
    id: row.id ?? row.MemberId,
    name: row.name ?? row.FullName ?? "Chưa rõ tên",
    birthDate: row.birth_date ?? row.BirthDate ?? null,
    location: row.location ?? row.Location ?? null,
    depth: Number(row.depth ?? row.GenerationsUp ?? row.GenerationsDown ?? 0),
  }));
}

function groupByDepth(rows, maxDepth) {
  const filtered = maxDepth ? rows.filter((r) => r.depth <= maxDepth) : rows;
  const groups = new Map();
  for (const row of filtered) {
    if (!groups.has(row.depth)) groups.set(row.depth, []);
    groups.get(row.depth).push(row);
  }
  return [...groups.entries()].sort((a, b) => a[0] - b[0]);
}

function LineageColumn({ title, badgeClass, groups, labelFn, onPick }) {
  const total = groups.reduce((sum, [, items]) => sum + items.length, 0);
  return (
    <div className="space-y-3 rounded-xl border border-stone-200 bg-stone-50/70 p-4">
      <div className="flex items-center justify-between gap-2">
        <h4 className="font-semibold text-forest">{title}</h4>
        <span
          className={`rounded-full px-2.5 py-0.5 text-xs font-medium ${badgeClass}`}
        >
          {total} người
        </span>
      </div>

      {!groups.length ? (
        <p className="text-sm text-stone-500">Chưa ghi nhận trong phả hệ.</p>
      ) : (
        <div className="max-h-72 space-y-3 overflow-y-auto pr-1">
          {groups.map(([depth, items]) => (
            <div key={depth} className="space-y-1.5">
              <p className="text-xs font-semibold uppercase tracking-wide text-stone-500">
                {labelFn(depth)} ({items.length})
              </p>
              <ul className="space-y-1">
                {items.map((item) => (
                  <li key={item.id}>
                    <button
                      type="button"
                      onClick={() => onPick(item.id)}
                      className="flex w-full items-center justify-between gap-2 rounded-lg border border-stone-200 bg-white px-3 py-2 text-left text-sm transition hover:border-forest hover:bg-sage/40"
                    >
                      <span className="font-medium text-stone-800">
                        {item.name}
                      </span>
                      <span className="shrink-0 text-xs text-stone-500">
                        {item.birthDate ? item.birthDate.slice(0, 4) : "—"}
                      </span>
                    </button>
                  </li>
                ))}
              </ul>
            </div>
          ))}
        </div>
      )}
    </div>
  );
}

function TreeCanvas({ data, familyId, user }) {
  const graph = useMemo(() => layoutTree(data), [data]);
  const [animation, setAnimation] = useState(
    () =>
      data.nodes.length < 300 &&
      !window.matchMedia("(prefers-reduced-motion: reduce)").matches,
  );
  const [selectedId, setSelectedId] = useState(null);
  const [maxDepth, setMaxDepth] = useState(0); // 0 = tất cả các đời

  const selectedNode = useMemo(
    () => graph.nodes.find((n) => n.id === selectedId) || null,
    [graph.nodes, selectedId],
  );

  // Gọi API lấy toàn bộ tổ tiên & hậu duệ nhiều đời từ MemberClosure khi click vào node
  const lineageQuery = useQuery({
    queryKey: ["genealogy", user.id, familyId, "lineage-quick", selectedId],
    queryFn: () => genealogyApi.relations(familyId, selectedId),
    enabled: Boolean(selectedId),
  });

  const ancestors = useMemo(
    () => normalizeRows(lineageQuery.data?.ancestors),
    [lineageQuery.data],
  );
  const descendants = useMemo(
    () => normalizeRows(lineageQuery.data?.descendants),
    [lineageQuery.data],
  );

  const ancestorGroups = useMemo(
    () => groupByDepth(ancestors, maxDepth),
    [ancestors, maxDepth],
  );
  const descendantGroups = useMemo(
    () => groupByDepth(descendants, maxDepth),
    [descendants, maxDepth],
  );

  // Tập ID đang được tô sáng trên sơ đồ cây theo giới hạn đời
  const ancestorIds = useMemo(
    () =>
      new Set(
        (maxDepth
          ? ancestors.filter((r) => r.depth <= maxDepth)
          : ancestors
        ).map((r) => r.id),
      ),
    [ancestors, maxDepth],
  );
  const descendantIds = useMemo(
    () =>
      new Set(
        (maxDepth
          ? descendants.filter((r) => r.depth <= maxDepth)
          : descendants
        ).map((r) => r.id),
      ),
    [descendants, maxDepth],
  );

  const styledNodes = useMemo(() => {
    if (!selectedId) return graph.nodes;
    return graph.nodes.map((node) => {
      if (node.id === selectedId) {
        return {
          ...node,
          style: {
            ...node.style,
            borderColor: "#244b3e",
            borderWidth: 2.5,
            background: "#e7f3ee",
            boxShadow: "0 0 0 3px rgba(36, 75, 62, 0.2)",
            opacity: 1,
          },
        };
      }
      if (ancestorIds.has(node.id)) {
        return {
          ...node,
          style: {
            ...node.style,
            borderColor: "#2563eb",
            borderWidth: 2,
            background: "#eff6ff",
            opacity: 1,
          },
        };
      }
      if (descendantIds.has(node.id)) {
        return {
          ...node,
          style: {
            ...node.style,
            borderColor: "#d97706",
            borderWidth: 2,
            background: "#fffbeb",
            opacity: 1,
          },
        };
      }
      return {
        ...node,
        style: {
          ...node.style,
          opacity: lineageQuery.isFetching ? 0.85 : 0.32,
        },
      };
    });
  }, [
    graph.nodes,
    selectedId,
    ancestorIds,
    descendantIds,
    lineageQuery.isFetching,
  ]);

  const edges = useMemo(() => {
    const activeIds = selectedId
      ? new Set([selectedId, ...ancestorIds, ...descendantIds])
      : null;
    return graph.edges.map((edge) => {
      const highlighted =
        !activeIds ||
        (activeIds.has(edge.source) && activeIds.has(edge.target));
      return {
        ...edge,
        animated: animation && edge.kind === "parent_child" && highlighted,
        style: {
          ...edge.style,
          opacity: highlighted ? 1 : 0.18,
          strokeWidth: highlighted && activeIds ? 2.2 : 1.5,
        },
      };
    });
  }, [graph.edges, animation, selectedId, ancestorIds, descendantIds]);

  if (!graph.nodes.length) {
    return (
      <p className="rounded-xl bg-white p-5">Gia đình chưa có hồ sơ gia phả.</p>
    );
  }

  return (
    <div className="space-y-4">
      <div className="flex flex-wrap items-center gap-4 text-sm text-stone-600">
        <p>
          {graph.nodes.length} thành viên · {graph.edges.length} quan hệ
        </p>
        <label className="flex items-center gap-1.5">
          <input
            type="checkbox"
            checked={animation}
            onChange={(e) => setAnimation(e.target.checked)}
          />
          Chuyển động quan hệ
        </label>
        {selectedNode && (
          <button
            type="button"
            onClick={() => setSelectedId(null)}
            className="ml-auto rounded-lg border border-stone-300 bg-white px-3 py-1 text-xs font-medium text-stone-700 hover:bg-stone-50"
          >
            Bỏ chọn ({selectedNode.data.label})
          </button>
        )}
      </div>

      <p className="text-sm text-stone-500">
        Nhấp vào từng thành viên trên cây để xem nhanh tổ tiên và hậu duệ nhiều
        đời. Đường xanh: cha/mẹ–con; đường vàng đứt: hôn nhân.
      </p>

      {graph.hasCycle && (
        <p role="alert" className="text-red-700">
          Dữ liệu có chu trình cha–con. Cần TV2 kiểm tra quan hệ; đồ thị vẫn
          hiển thị các hồ sơ.
        </p>
      )}

      <div
        className="h-[65vh] min-h-[400px] w-full overflow-hidden rounded-2xl border border-stone-200 bg-white"
        aria-label="Đồ thị gia phả"
      >
        <ReactFlow
          nodes={styledNodes}
          edges={edges}
          fitView
          minZoom={0.01}
          maxZoom={2}
          nodesDraggable={false}
          nodesConnectable={false}
          edgesUpdatable={false}
          onlyRenderVisibleElements
          onNodeClick={(_, node) =>
            setSelectedId((prev) => (prev === node.id ? null : node.id))
          }
          onPaneClick={() => setSelectedId(null)}
        >
          <Background color="#dbe4d8" />
          <Controls showInteractive={false} />
          {graph.nodes.length < 300 && <MiniMap pannable zoomable />}
        </ReactFlow>
      </div>

      {selectedNode && (
        <section
          aria-label="Chi tiết tổ tiên và hậu duệ"
          className="space-y-4 rounded-2xl border border-stone-200 bg-white p-5 shadow-sm"
        >
          <div className="flex flex-wrap items-start justify-between gap-3 border-b border-stone-200 pb-3">
            <div>
              <h3 className="text-lg font-bold text-forest">
                {selectedNode.data.label}
              </h3>
              <p className="mt-0.5 text-sm text-stone-600">
                Ngày sinh: {selectedNode.data.birthDate || "Chưa ghi"} · Chú
                thích màu trên cây:{" "}
                <span className="font-medium text-blue-700">
                  Xanh dương = Tổ tiên
                </span>{" "}
                ·{" "}
                <span className="font-medium text-amber-700">
                  Vàng = Hậu duệ
                </span>
              </p>
            </div>

            <div className="flex items-center gap-3">
              <label className="flex items-center gap-2 text-sm text-stone-700">
                <span>Phạm vi đời:</span>
                <select
                  className={`${fieldClass} w-auto py-1.5`}
                  value={maxDepth}
                  onChange={(e) => setMaxDepth(Number(e.target.value))}
                >
                  <option value={0}>Tất cả các đời</option>
                  <option value={1}>1 đời gần nhất</option>
                  <option value={2}>Trong vòng 2 đời</option>
                  <option value={3}>Trong vòng 3 đời</option>
                  <option value={4}>Trong vòng 4 đời</option>
                </select>
              </label>
              <button
                type="button"
                onClick={() => setSelectedId(null)}
                className="text-sm text-stone-500 underline hover:text-stone-800"
              >
                Đóng
              </button>
            </div>
          </div>

          <QueryState query={lineageQuery} />

          {lineageQuery.isSuccess && (
            <div className="grid gap-4 md:grid-cols-2">
              <LineageColumn
                title="Tổ tiên (Các đời trên)"
                badgeClass="bg-blue-100 text-blue-800"
                groups={ancestorGroups}
                labelFn={ancestorLabel}
                onPick={(id) => setSelectedId(id)}
              />
              <LineageColumn
                title="Hậu duệ (Các đời dưới)"
                badgeClass="bg-amber-100 text-amber-800"
                groups={descendantGroups}
                labelFn={descendantLabel}
                onPick={(id) => setSelectedId(id)}
              />
            </div>
          )}
        </section>
      )}
    </div>
  );
}

function TreeWorkspace({ familyId, user }) {
  const query = useQuery({
    queryKey: ["tv4", user.id, familyId, "family-tree"],
    queryFn: () => heritageApi.tree(familyId),
  });
  return (
    <>
      <QueryState query={query} />
      {query.data && (
        <TreeCanvas data={query.data} familyId={familyId} user={user} />
      )}
      <Relationships familyId={familyId} user={user} />
    </>
  );
}

export function FamilyTree() {
  return (
    <FamilyScope
      title="Cây gia phả"
      description="Khám phá quan hệ và kết nối giữa các thế hệ trong gia đình."
    >
      {(familyId, user) => (
        <TreeWorkspace key={familyId} familyId={familyId} user={user} />
      )}
    </FamilyScope>
  );
}
