import { useEffect, useState } from "react";
import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { useAuth } from "@/features/auth/hooks/useAuth";
import { getApiErrorMessage } from "@/shared/api/client";
import { dateTime } from "@/shared/dates";
import {
  deleteAiChatMessage,
  explainRelationship,
  getAccessibleFamilies,
  getAiChatHistory,
  getFamilyMembers,
  getHeritageItems,
  getRecommendations,
  semanticSearch,
  summarizeContent,
  syncPendingKnowledge,
} from "../api/aiAssistantApi";

const TABS = [
  { id: "search", label: "Trợ lý Tri thức & Tìm kiếm" },
  { id: "kinship", label: "Giải thích Quan hệ" },
  { id: "summarize", label: "Tóm tắt Nội dung" },
  { id: "recommend", label: "Đề xuất Liên quan" },
  { id: "history", label: "Lịch sử Chat & Xuất file" },
];

const QUERY_TYPE_LABELS = {
  semantic_search: "Trợ lý Tri thức & Tìm kiếm",
  kinship_explain: "Giải thích Quan hệ",
  summarization: "Tóm tắt Nội dung",
  recommendation: "Đề xuất Liên quan",
  general: "Hỏi đáp chung",
};

function downloadBlob(content, filename, mimeType) {
  const blob = new Blob([content], { type: mimeType });
  const url = URL.createObjectURL(blob);
  const link = document.createElement("a");
  link.href = url;
  link.download = filename;
  document.body.appendChild(link);
  link.click();
  document.body.removeChild(link);
  setTimeout(() => URL.revokeObjectURL(url), 5000);
}

export function AiAssistant() {
  const { user } = useAuth();
  const queryClient = useQueryClient();
  const isManager = user?.role === "admin" || user?.role === "family_head";

  const [activeTab, setActiveTab] = useState("search");
  const [familyId, setFamilyId] = useState("");

  // States cho Tab 5: Lịch sử Chat & Xuất file
  const [historyFilterType, setHistoryFilterType] = useState("");
  const [historyKeyword, setHistoryKeyword] = useState("");
  const [onlyMine, setOnlyMine] = useState(false);

  // States cho Tab 1: Tìm kiếm ngữ nghĩa
  const [queryText, setQueryText] = useState(
    "Dòng họ Nguyễn Văn có nghề truyền thống gì và nhà thờ họ được dựng năm nào?"
  );
  const [topK, setTopK] = useState(3);

  // States cho Tab 2: Giải thích quan hệ
  const [memberAId, setMemberAId] = useState("");
  const [memberBId, setMemberBId] = useState("");
  const [kinshipQuestion, setKinshipQuestion] = useState("");

  // States cho Tab 3: Tóm tắt nội dung
  const [selectedItemId, setSelectedItemId] = useState("");
  const [customTitle, setCustomTitle] = useState("");
  const [customContent, setCustomContent] = useState("");
  const [maxSentences, setMaxSentences] = useState(3);

  // States cho Tab 4: Đề xuất
  const [anchorMemberId, setAnchorMemberId] = useState("");
  const [topicQuery, setTopicQuery] = useState("");

  // Tải danh sách gia đình
  const familiesQuery = useQuery({
    queryKey: ["ai-families"],
    queryFn: ({ signal }) => getAccessibleFamilies(signal),
  });

  useEffect(() => {
    if (!familyId && familiesQuery.data?.length > 0) {
      setFamilyId(familiesQuery.data[0].id);
    }
  }, [familiesQuery.data, familyId]);

  // Tải danh sách thành viên trong gia đình đang chọn
  const membersQuery = useQuery({
    queryKey: ["ai-members", familyId],
    queryFn: ({ signal }) => getFamilyMembers(familyId, signal),
    enabled: Boolean(familyId),
  });

  useEffect(() => {
    const list = membersQuery.data || [];
    if (list.length > 0) {
      if (!memberAId) setMemberAId(list[0].id);
      if (!memberBId) setMemberBId(list[list.length > 1 ? 1 : 0].id);
      if (!anchorMemberId) setAnchorMemberId(list[0].id);
    }
  }, [membersQuery.data, memberAId, memberBId, anchorMemberId]);

  // Tải danh sách tư liệu di sản trong gia đình đang chọn
  const itemsQuery = useQuery({
    queryKey: ["ai-heritage-items", familyId],
    queryFn: ({ signal }) => getHeritageItems(familyId, signal),
    enabled: Boolean(familyId),
  });

  useEffect(() => {
    const items = itemsQuery.data || [];
    if (items.length > 0 && !selectedItemId) {
      setSelectedItemId(items[0].id);
    }
  }, [itemsQuery.data, selectedItemId]);

  // Tải lịch sử hỏi đáp AI từ bảng reports.AiChatMessages
  const chatHistoryQuery = useQuery({
    queryKey: ["ai-chat-history", familyId, historyFilterType, onlyMine],
    queryFn: ({ signal }) =>
      getAiChatHistory(
        {
          family_id: familyId,
          ...(historyFilterType ? { query_type: historyFilterType } : {}),
          only_mine: onlyMine,
          limit: 100,
        },
        signal
      ),
    enabled: Boolean(familyId),
  });

  const refreshHistory = () => {
    queryClient.invalidateQueries({ queryKey: ["ai-chat-history"] });
  };

  const deleteHistoryMutation = useMutation({
    mutationFn: (messageId) => deleteAiChatMessage(messageId),
    onSuccess: refreshHistory,
  });

  // Mutations gọi API AI
  const syncMutation = useMutation({
    mutationFn: () =>
      syncPendingKnowledge({ family_id: familyId, sentences_per_chunk: 3, limit: 20 }),
  });

  const searchMutation = useMutation({
    mutationFn: (e) => {
      e.preventDefault();
      return semanticSearch({
        family_id: familyId,
        query: queryText,
        top_k: Number(topK),
        min_score: 0.25,
        generate_answer: true,
      });
    },
    onSuccess: refreshHistory,
  });

  const kinshipMutation = useMutation({
    mutationFn: (e) => {
      e.preventDefault();
      return explainRelationship({
        family_id: familyId,
        member_a_id: memberAId,
        member_b_id: memberBId,
        question: kinshipQuestion.trim() || undefined,
      });
    },
    onSuccess: refreshHistory,
  });

  const summarizeMutation = useMutation({
    mutationFn: (e) => {
      e.preventDefault();
      return summarizeContent({
        family_id: familyId,
        source_type: selectedItemId ? "heritage" : null,
        source_id: selectedItemId || null,
        title: customTitle.trim() || null,
        content: customContent.trim() || null,
        max_sentences: Number(maxSentences),
        save_to_chunks: true,
      });
    },
    onSuccess: refreshHistory,
  });

  const recommendMutation = useMutation({
    mutationFn: (e) => {
      e.preventDefault();
      return getRecommendations({
        family_id: familyId,
        member_id: anchorMemberId || null,
        topic_query: topicQuery.trim() || null,
        top_k: 4,
        min_score: 0.2,
      });
    },
    onSuccess: refreshHistory,
  });

  const historyItems = (chatHistoryQuery.data?.items || []).filter((item) => {
    if (!historyKeyword.trim()) return true;
    const kw = historyKeyword.trim().toLowerCase();
    return (
      (item.question || "").toLowerCase().includes(kw) ||
      (item.answer || "").toLowerCase().includes(kw) ||
      (item.user_name || "").toLowerCase().includes(kw)
    );
  });

  const currentFamilyName =
    (familiesQuery.data || []).find((f) => f.id === familyId)?.name || "Gia-dinh";

  function handleExportTxt() {
    if (!historyItems.length) return;
    const lines = [
      "=====================================================================",
      `LỊCH SỬ HỎI ĐÁP TRỢ LÝ AI DÒNG HỌ (${currentFamilyName.toUpperCase()})`,
      `Thời gian xuất: ${new Date().toLocaleString("vi-VN")}`,
      `Tổng số bản ghi: ${historyItems.length}`,
      "=====================================================================",
      "",
    ];
    historyItems.forEach((item, index) => {
      lines.push(
        `[#${index + 1}] ${dateTime(item.created_at)} | Người hỏi: ${item.user_name || "Thành viên"} | Chức năng: ${
          QUERY_TYPE_LABELS[item.query_type] || item.query_type
        }`
      );
      lines.push(`• Câu hỏi: ${item.question}`);
      lines.push(`• Trợ lý AI trả lời:\n${item.answer}`);
      lines.push("---------------------------------------------------------------------");
      lines.push("");
    });
    downloadBlob(
      lines.join("\r\n"),
      `lich-su-chat-ai-${familyId.slice(0, 8)}.txt`,
      "text/plain;charset=utf-8"
    );
  }

  function handleExportCsv() {
    if (!historyItems.length) return;
    const escapeCsv = (val) => `"${String(val ?? "").replace(/"/g, '""')}"`;
    const rows = [
      ["STT", "Thời gian", "Gia đình", "Người hỏi", "Chức năng", "Câu hỏi", "Câu trả lời AI"].map(
        escapeCsv
      ).join(","),
    ];
    historyItems.forEach((item, idx) => {
      rows.push(
        [
          idx + 1,
          dateTime(item.created_at),
          item.family_name || currentFamilyName,
          item.user_name || "Thành viên",
          QUERY_TYPE_LABELS[item.query_type] || item.query_type,
          item.question,
          item.answer,
        ]
          .map(escapeCsv)
          .join(",")
      );
    });
    // Thêm BOM \uFEFF để Microsoft Excel hiển thị đúng tiếng Việt có dấu
    downloadBlob(
      "\uFEFF" + rows.join("\r\n"),
      `lich-su-chat-ai-${familyId.slice(0, 8)}.csv`,
      "text/csv;charset=utf-8"
    );
  }

  function handleExportJson() {
    if (!historyItems.length) return;
    const payload = {
      family_id: familyId,
      family_name: currentFamilyName,
      exported_at: new Date().toISOString(),
      total: historyItems.length,
      items: historyItems,
    };
    downloadBlob(
      JSON.stringify(payload, null, 2),
      `lich-su-chat-ai-${familyId.slice(0, 8)}.json`,
      "application/json;charset=utf-8"
    );
  }

  return (
    <div className="mx-auto max-w-6xl space-y-6 p-6">
      <div className="flex flex-wrap items-center justify-between gap-4 border-b pb-4">
        <div>
          <h1 className="text-2xl font-bold text-slate-900">
            Trợ lý AI Dòng họ (Gemini RAG)
          </h1>
          <p className="text-sm text-slate-600">
            Tìm kiếm ngữ nghĩa, giải thích vai vế gia phả, tóm tắt di sản và đề xuất kết nối
          </p>
        </div>

        <div className="flex items-center gap-3">
          <label className="text-sm font-medium text-slate-700">Gia đình:</label>
          <select
            value={familyId}
            onChange={(e) => {
              setFamilyId(e.target.value);
              setMemberAId("");
              setMemberBId("");
              setAnchorMemberId("");
              setSelectedItemId("");
            }}
            className="rounded-lg border border-slate-300 bg-white px-3 py-2 text-sm"
          >
            {(familiesQuery.data || []).map((f) => (
              <option key={f.id} value={f.id}>
                {f.name}
              </option>
            ))}
          </select>

          {isManager && (
            <button
              type="button"
              onClick={() => syncMutation.mutate()}
              disabled={!familyId || syncMutation.isPending}
              className="rounded-lg bg-emerald-700 px-3 py-2 text-sm font-medium text-white hover:bg-emerald-800 disabled:opacity-50"
            >
              {syncMutation.isPending ? "Đang lập chỉ mục..." : "Đồng bộ Vector AI"}
            </button>
          )}
        </div>
      </div>

      {syncMutation.isSuccess && (
        <div className="rounded-lg bg-emerald-50 p-3 text-sm text-emerald-800">
          Đã đồng bộ {syncMutation.data.sources_processed} tư liệu/bài viết (
          {syncMutation.data.total_chunks_upserted} đoạn Vector).
        </div>
      )}
      {syncMutation.isError && (
        <div className="rounded-lg bg-red-50 p-3 text-sm text-red-700">
          {getApiErrorMessage(syncMutation.error)}
        </div>
      )}

      {/* Thanh chuyển Tab */}
      <div className="flex flex-wrap gap-2 border-b pb-2">
        {TABS.map((t) => (
          <button
            key={t.id}
            type="button"
            onClick={() => setActiveTab(t.id)}
            className={`rounded-lg px-4 py-2 text-sm font-medium transition ${
              activeTab === t.id
                ? "bg-slate-900 text-white"
                : "bg-slate-100 text-slate-700 hover:bg-slate-200"
            }`}
          >
            {t.label}
            {t.id === "history" && chatHistoryQuery.data?.total > 0
              ? ` (${chatHistoryQuery.data.total})`
              : ""}
          </button>
        ))}
      </div>

      {/* TAB 1: TÌM KIẾM NGỮ NGHĨA & HỎI ĐÁP RAG */}
      {activeTab === "search" && (
        <section className="space-y-4 rounded-xl border bg-white p-5 shadow-sm">
          <form onSubmit={(e) => searchMutation.mutate(e)} className="space-y-4">
            <div>
              <label className="block text-sm font-medium text-slate-700">
                Câu hỏi về lịch sử, di sản hoặc tin tức dòng họ
              </label>
              <textarea
                rows={3}
                value={queryText}
                maxLength={2000}
                onChange={(e) => setQueryText(e.target.value)}
                className="mt-1 w-full rounded-lg border border-slate-300 p-3 text-sm"
                placeholder="Nhập câu hỏi bằng tiếng Việt tự nhiên..."
                required
              />
            </div>
            <div className="flex items-center justify-between">
              <div className="flex items-center gap-2 text-sm">
                <span>Số đoạn trích xuất (Top-K):</span>
                <input
                  type="number"
                  min={1}
                  max={10}
                  value={topK}
                  required
                  onChange={(e) => setTopK(e.target.value)}
                  className="w-20 rounded border px-2 py-1"
                />
              </div>
              <button
                type="submit"
                disabled={!familyId || searchMutation.isPending}
                className="rounded-lg bg-slate-900 px-5 py-2 text-sm font-medium text-white hover:bg-slate-800 disabled:opacity-50"
              >
                {searchMutation.isPending ? "AI đang suy nghĩ..." : "Hỏi Trợ lý AI"}
              </button>
            </div>
          </form>

          {searchMutation.isError && (
            <p className="text-sm text-red-600">{getApiErrorMessage(searchMutation.error)}</p>
          )}

          {searchMutation.data && (
            <div className="space-y-4 border-t pt-4">
              {searchMutation.data.ai_answer && (
                <div className="rounded-lg bg-amber-50/70 border border-amber-200 p-4">
                  <h3 className="font-semibold text-slate-900">Câu trả lời từ Trợ lý AI:</h3>
                  <p className="mt-2 whitespace-pre-line text-sm leading-relaxed text-slate-800">
                    {searchMutation.data.ai_answer}
                  </p>
                </div>
              )}

              <div>
                <h4 className="text-sm font-semibold text-slate-700">
                  Các đoạn tư liệu khớp ngữ nghĩa trong CSDL ({searchMutation.data.total_matches}):
                </h4>
                <div className="mt-2 grid gap-3">
                  {searchMutation.data.matches.map((hit) => (
                    <div key={hit.chunk_id} className="rounded-lg border p-3 text-sm">
                      <div className="flex justify-between font-medium text-slate-900">
                        <span>
                          [{hit.source_type}] {hit.source_title} (Đoạn #{hit.chunk_index})
                        </span>
                        <span className="text-emerald-700">
                          Cosine: {(hit.similarity_score * 100).toFixed(1)}%
                        </span>
                      </div>
                      <p className="mt-1 text-slate-600">{hit.chunk_text}</p>
                    </div>
                  ))}
                </div>
              </div>
            </div>
          )}
        </section>
      )}

      {/* TAB 2: GIẢI THÍCH MỐI QUAN HỆ GIA PHẢ */}
      {activeTab === "kinship" && (
        <section className="space-y-4 rounded-xl border bg-white p-5 shadow-sm">
          <form onSubmit={(e) => kinshipMutation.mutate(e)} className="space-y-4">
            <div className="grid gap-4 md:grid-cols-2">
              <div>
                <label className="block text-sm font-medium text-slate-700">
                  Thành viên thứ nhất (A)
                </label>
                <select
                  value={memberAId}
                  onChange={(e) => setMemberAId(e.target.value)}
                  className="mt-1 w-full rounded-lg border p-2.5 text-sm"
                  required
                >
                  {(membersQuery.data || []).map((m) => (
                    <option key={m.id} value={m.id}>
                      {m.full_name}
                    </option>
                  ))}
                </select>
              </div>

              <div>
                <label className="block text-sm font-medium text-slate-700">
                  Thành viên thứ hai (B)
                </label>
                <select
                  value={memberBId}
                  onChange={(e) => setMemberBId(e.target.value)}
                  className="mt-1 w-full rounded-lg border p-2.5 text-sm"
                  required
                >
                  {(membersQuery.data || []).map((m) => (
                    <option key={m.id} value={m.id}>
                      {m.full_name}
                    </option>
                  ))}
                </select>
              </div>
            </div>

            <div>
              <label className="block text-sm font-medium text-slate-700">
                Câu hỏi bổ sung (tùy chọn)
              </label>
              <input
                type="text"
                value={kinshipQuestion}
                onChange={(e) => setKinshipQuestion(e.target.value)}
                placeholder="Ví dụ: Trong dịp lễ giỗ tổ, hai người xưng hô thế nào cho đúng vai vế?"
                className="mt-1 w-full rounded-lg border p-2.5 text-sm"
              />
            </div>

            <button
              type="submit"
              disabled={!memberAId || !memberBId || kinshipMutation.isPending}
              className="rounded-lg bg-slate-900 px-5 py-2 text-sm font-medium text-white hover:bg-slate-800 disabled:opacity-50"
            >
              {kinshipMutation.isPending
                ? "Đang tra cứu Bảng bao đóng & gọi AI..."
                : "Giải thích Quan hệ & Cách xưng hô"}
            </button>
          </form>

          {kinshipMutation.isError && (
            <p className="text-sm text-red-600">{getApiErrorMessage(kinshipMutation.error)}</p>
          )}

          {kinshipMutation.data && (
            <div className="space-y-4 border-t pt-4 text-sm">
              <div className="rounded-lg bg-slate-50 p-3 space-y-1">
                <p>
                  <strong>Tổ tiên chung gần nhất (LCA):</strong>{" "}
                  {kinshipMutation.data.relationship_path.common_ancestor_name || "Qua hôn nhân"}
                  {kinshipMutation.data.relationship_path.depth_from_ancestor_to_a != null && (
                    <span className="ml-2 text-xs text-slate-600">
                      (DepthA = {kinshipMutation.data.relationship_path.depth_from_ancestor_to_a}, DepthB ={" "}
                      {kinshipMutation.data.relationship_path.depth_from_ancestor_to_b})
                    </span>
                  )}
                </p>
                <p>
                  <strong>Giới tính & Nhánh phả hệ:</strong>{" "}
                  A:{" "}
                  {kinshipMutation.data.relationship_path.member_a_gender === "male"
                    ? "Nam"
                    : kinshipMutation.data.relationship_path.member_a_gender === "female"
                      ? "Nữ"
                      : "Khác/Chưa rõ"}{" "}
                  | B:{" "}
                  {kinshipMutation.data.relationship_path.member_b_gender === "male"
                    ? "Nam"
                    : kinshipMutation.data.relationship_path.member_b_gender === "female"
                      ? "Nữ"
                      : "Khác/Chưa rõ"}
                  {kinshipMutation.data.relationship_path.lineage_side && (
                    <span>
                      {" "}
                      | Nhánh:{" "}
                      {kinshipMutation.data.relationship_path.lineage_side === "paternal"
                        ? "Bên Nội (paternal)"
                        : kinshipMutation.data.relationship_path.lineage_side === "maternal"
                          ? "Bên Ngoại (maternal)"
                          : kinshipMutation.data.relationship_path.lineage_side}
                    </span>
                  )}
                  {kinshipMutation.data.relationship_path.is_b_branch_senior != null && (
                    <span>
                      {" "}
                      | Thứ bậc nhánh B:{" "}
                      {kinshipMutation.data.relationship_path.is_b_branch_senior
                        ? "Vai Trên (Lớn hơn)"
                        : "Vai Dưới (Nhỏ hơn)"}
                    </span>
                  )}
                </p>
                <p>
                  <strong>Đường đi tới A:</strong>{" "}
                  {kinshipMutation.data.relationship_path.path_from_ancestor_to_a}
                </p>
                <p>
                  <strong>Đường đi tới B:</strong>{" "}
                  {kinshipMutation.data.relationship_path.path_from_ancestor_to_b}
                </p>
                <p>
                  <strong>Phân giải danh xưng từ SQL Server:</strong>{" "}
                  {kinshipMutation.data.relationship_path.suggested_kinship}
                </p>
              </div>

              <div className="rounded-lg border border-emerald-200 bg-emerald-50/60 p-4">
                <h3 className="font-semibold text-slate-900">Lời giải thích từ AI:</h3>
                <p className="mt-2 whitespace-pre-line leading-relaxed text-slate-800">
                  {kinshipMutation.data.ai_explanation}
                </p>
              </div>
            </div>
          )}

          {/* Bảng quy chuẩn cách xưng hô gia tộc Việt Nam */}
          <div className="mt-4 overflow-x-auto rounded-lg border border-slate-200 bg-slate-50/60 p-4">
            <h3 className="text-sm font-semibold text-slate-800">
              Bảng quy chuẩn Cách gọi (Hô) & Cách tự xưng trong gia tộc
            </h3>
            <table className="mt-2 w-full text-left text-xs text-slate-700">
              <thead>
                <tr className="border-b border-slate-200 font-semibold text-slate-900">
                  <th className="py-2 pr-3">Mối quan hệ</th>
                  <th className="py-2 pr-3">Cách gọi (Hô)</th>
                  <th className="py-2">Cách tự xưng</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-slate-200/70">
                <tr>
                  <td className="py-1.5 pr-3 font-medium">Bố mẹ</td>
                  <td className="py-1.5 pr-3">Bố / Mẹ (hoặc Thầy / U ở vùng quê cũ)</td>
                  <td className="py-1.5">Con</td>
                </tr>
                <tr>
                  <td className="py-1.5 pr-3 font-medium">Ông bà</td>
                  <td className="py-1.5 pr-3">Ông / Bà (Nội hoặc Ngoại)</td>
                  <td className="py-1.5">Cháu / Con</td>
                </tr>
                <tr>
                  <td className="py-1.5 pr-3 font-medium">Các đời trên nữa</td>
                  <td className="py-1.5 pr-3">Cụ (đời thứ 4) → Kị (đời thứ 5)</td>
                  <td className="py-1.5">Cháu / Chắt</td>
                </tr>
                <tr>
                  <td className="py-1.5 pr-3 font-medium">Anh/Chị của Bố</td>
                  <td className="py-1.5 pr-3">Bác (kể cả anh trai hay chị gái của bố)</td>
                  <td className="py-1.5">Cháu</td>
                </tr>
                <tr>
                  <td className="py-1.5 pr-3 font-medium">Em trai của Bố</td>
                  <td className="py-1.5 pr-3">Chú (vợ của chú gọi là Thím)</td>
                  <td className="py-1.5">Cháu</td>
                </tr>
                <tr>
                  <td className="py-1.5 pr-3 font-medium">Em gái của Bố</td>
                  <td className="py-1.5 pr-3">Cô (chồng của cô gọi là Chú hoặc Dượng)</td>
                  <td className="py-1.5">Cháu</td>
                </tr>
                <tr>
                  <td className="py-1.5 pr-3 font-medium">Anh/Em trai của Mẹ</td>
                  <td className="py-1.5 pr-3">Cậu (vợ của cậu gọi là Mợ)</td>
                  <td className="py-1.5">Cháu</td>
                </tr>
                <tr>
                  <td className="py-1.5 pr-3 font-medium">Chị của Mẹ</td>
                  <td className="py-1.5 pr-3">Bác (chồng của bác gọi là Bác)</td>
                  <td className="py-1.5">Cháu</td>
                </tr>
                <tr>
                  <td className="py-1.5 pr-3 font-medium">Em gái của Mẹ</td>
                  <td className="py-1.5 pr-3">Dì (chồng của dì gọi là Chú hoặc Dượng)</td>
                  <td className="py-1.5">Cháu</td>
                </tr>
                <tr>
                  <td className="py-1.5 pr-3 font-medium">Anh chị em ruột/họ</td>
                  <td className="py-1.5 pr-3">Anh / Chị / Em (đính kèm Cả, Hai, Ba... Út)</td>
                  <td className="py-1.5">Em / Anh / Chị</td>
                </tr>
              </tbody>
            </table>
          </div>
        </section>
      )}

      {/* TAB 3: TÓM TẮT NỘI DUNG BẰNG AI */}
      {activeTab === "summarize" && (
        <section className="space-y-4 rounded-xl border bg-white p-5 shadow-sm">
          <form onSubmit={(e) => summarizeMutation.mutate(e)} className="space-y-4">
            <div>
              <label className="block text-sm font-medium text-slate-700">
                Chọn tư liệu di sản có sẵn trong CSDL
              </label>
              <select
                value={selectedItemId}
                onChange={(e) => setSelectedItemId(e.target.value)}
                className="mt-1 w-full rounded-lg border p-2.5 text-sm"
              >
                <option value="">-- Hoặc tự nhập văn bản bên dưới --</option>
                {(itemsQuery.data || [])
                  .filter((it) => it.type !== "photo")
                  .map((it) => (
                    <option key={it.id} value={it.id}>
                      [{it.type}] {it.title}
                    </option>
                  ))}
              </select>
            </div>

            {!selectedItemId && (
              <>
                <div>
                  <label className="block text-sm font-medium text-slate-700">Tiêu đề</label>
                  <input
                    type="text"
                    value={customTitle}
                    required
                    maxLength={300}
                    onChange={(e) => setCustomTitle(e.target.value)}
                    className="mt-1 w-full rounded-lg border p-2.5 text-sm"
                    placeholder="Nhập tiêu đề văn bản..."
                  />
                </div>
                <div>
                  <label className="block text-sm font-medium text-slate-700">
                    Nội dung cần tóm tắt
                  </label>
                  <textarea
                    rows={4}
                    value={customContent}
                    required
                    maxLength={20000}
                    onChange={(e) => setCustomContent(e.target.value)}
                    className="mt-1 w-full rounded-lg border p-2.5 text-sm"
                    placeholder="Dán nội dung câu chuyện hoặc tài liệu dài vào đây..."
                  />
                </div>
              </>
            )}

            <div className="flex items-center justify-between">
              <div className="flex items-center gap-2 text-sm">
                <span>Độ dài đoạn tóm tắt (số câu):</span>
                <input
                  type="number"
                  min={1}
                  max={10}
                  value={maxSentences}
                  required
                  onChange={(e) => setMaxSentences(e.target.value)}
                  className="w-20 rounded border px-2 py-1"
                />
              </div>
              <button
                type="submit"
                disabled={summarizeMutation.isPending}
                className="rounded-lg bg-slate-900 px-5 py-2 text-sm font-medium text-white hover:bg-slate-800 disabled:opacity-50"
              >
                {summarizeMutation.isPending ? "Đang tóm tắt..." : "Tóm tắt bằng AI"}
              </button>
            </div>
          </form>

          {summarizeMutation.isError && (
            <p className="text-sm text-red-600">{getApiErrorMessage(summarizeMutation.error)}</p>
          )}

          {summarizeMutation.data && (
            <div className="rounded-lg border bg-slate-50 p-4 text-sm">
              <h3 className="font-semibold text-slate-900">
                Bản tóm tắt: {summarizeMutation.data.title}
              </h3>
              <p className="mt-2 whitespace-pre-line leading-relaxed text-slate-800">
                {summarizeMutation.data.summary}
              </p>
              <p className="mt-2 text-xs text-slate-500">
                Đã cập nhật vào {summarizeMutation.data.updated_chunks} bản ghi KnowledgeChunks.
              </p>
            </div>
          )}
        </section>
      )}

      {/* TAB 4: AI ĐỀ XUẤT THÀNH VIÊN & TÀI NGUYÊN LIÊN QUAN */}
      {activeTab === "recommend" && (
        <section className="space-y-4 rounded-xl border bg-white p-5 shadow-sm">
          <form onSubmit={(e) => recommendMutation.mutate(e)} className="space-y-4">
            <div className="grid gap-4 md:grid-cols-2">
              <div>
                <label className="block text-sm font-medium text-slate-700">
                  Chọn thành viên làm mốc gợi ý
                </label>
                <select
                  value={anchorMemberId}
                  onChange={(e) => setAnchorMemberId(e.target.value)}
                  className="mt-1 w-full rounded-lg border p-2.5 text-sm"
                >
                  <option value="">-- Không chọn (Gợi ý theo chủ đề) --</option>
                  {(membersQuery.data || []).map((m) => (
                    <option key={m.id} value={m.id}>
                      {m.full_name}
                    </option>
                  ))}
                </select>
              </div>

              <div>
                <label className="block text-sm font-medium text-slate-700">
                  Từ khóa / Chủ đề quan tâm (tùy chọn)
                </label>
                <input
                  type="text"
                  value={topicQuery}
                  required={!anchorMemberId}
                  maxLength={500}
                  onChange={(e) => setTopicQuery(e.target.value)}
                  placeholder="Để trống sẽ tự động tổng hợp từ nghề nghiệp & chi họ..."
                  className="mt-1 w-full rounded-lg border p-2.5 text-sm"
                />
              </div>
            </div>

            <button
              type="submit"
              disabled={!familyId || recommendMutation.isPending}
              className="rounded-lg bg-slate-900 px-5 py-2 text-sm font-medium text-white hover:bg-slate-800 disabled:opacity-50"
            >
              {recommendMutation.isPending ? "Đang phân tích đề xuất..." : "Lấy Đề xuất từ AI"}
            </button>
          </form>

          {recommendMutation.isError && (
            <p className="text-sm text-red-600">{getApiErrorMessage(recommendMutation.error)}</p>
          )}

          {recommendMutation.data && (
            <div className="space-y-4 border-t pt-4 text-sm">
              <div className="rounded-lg bg-blue-50 p-3 text-blue-900">
                <p>
                  <strong>Ngữ cảnh tổng hợp từ SQL:</strong>{" "}
                  {recommendMutation.data.synthesized_query}
                </p>
                {recommendMutation.data.ai_recommendation_note && (
                  <p className="mt-1">{recommendMutation.data.ai_recommendation_note}</p>
                )}
              </div>

              <div className="grid gap-4 md:grid-cols-2">
                <div>
                  <h4 className="font-semibold text-slate-900">
                    Thành viên liên quan ({recommendMutation.data.related_members.length})
                  </h4>
                  <div className="mt-2 space-y-2">
                    {recommendMutation.data.related_members.map((m) => (
                      <div key={m.member_id} className="rounded-lg border p-3">
                        <div className="font-semibold text-slate-900">{m.full_name}</div>
                        <div className="text-xs text-emerald-700">{m.match_reason}</div>
                        <div className="mt-1 text-xs text-slate-600">
                          {[m.branch_name, m.latest_position, m.latest_company, m.location]
                            .filter(Boolean)
                            .join(" · ")}
                        </div>
                      </div>
                    ))}
                  </div>
                </div>

                <div>
                  <h4 className="font-semibold text-slate-900">
                    Tư liệu & Bài viết liên quan ({recommendMutation.data.related_resources.length})
                  </h4>
                  <div className="mt-2 space-y-2">
                    {recommendMutation.data.related_resources.map((r) => (
                      <div key={r.chunk_id} className="rounded-lg border p-3">
                        <div className="flex justify-between font-semibold text-slate-900">
                          <span>{r.source_title}</span>
                          <span className="text-xs text-emerald-700">
                            {(r.similarity_score * 100).toFixed(1)}%
                          </span>
                        </div>
                        <p className="mt-1 text-xs text-slate-600">{r.chunk_text}</p>
                      </div>
                    ))}
                  </div>
                </div>
              </div>
            </div>
          )}
        </section>
      )}

      {/* TAB 5: LỊCH SỬ CHAT & XUẤT FILE TRÊN WEB */}
      {activeTab === "history" && (
        <section className="space-y-4 rounded-xl border bg-white p-5 shadow-sm">
          <div className="flex flex-wrap items-center justify-between gap-3 border-b pb-4">
            <div>
              <h2 className="text-lg font-semibold text-slate-900">
                Lịch sử Hỏi đáp AI ({historyItems.length} bản ghi)
              </h2>
              <p className="text-xs text-slate-600">
                Dữ liệu lưu trực tiếp trong bảng <code>reports.AiChatMessages</code> trên SQL Server,
                sắp xếp mới nhất lên trên cùng.
              </p>
            </div>

            <div className="flex flex-wrap items-center gap-2">
              <button
                type="button"
                onClick={handleExportTxt}
                disabled={!historyItems.length}
                className="rounded-lg bg-emerald-700 px-3 py-2 text-xs font-semibold text-white hover:bg-emerald-800 disabled:opacity-50"
              >
                Xuất file TXT (.txt)
              </button>
              <button
                type="button"
                onClick={handleExportCsv}
                disabled={!historyItems.length}
                className="rounded-lg bg-blue-700 px-3 py-2 text-xs font-semibold text-white hover:bg-blue-800 disabled:opacity-50"
              >
                Xuất Excel / CSV (.csv)
              </button>
              <button
                type="button"
                onClick={handleExportJson}
                disabled={!historyItems.length}
                className="rounded-lg bg-slate-800 px-3 py-2 text-xs font-semibold text-white hover:bg-slate-900 disabled:opacity-50"
              >
                Xuất JSON (.json)
              </button>
              <button
                type="button"
                onClick={() => chatHistoryQuery.refetch()}
                className="rounded-lg border border-slate-300 bg-white px-3 py-2 text-xs font-semibold text-slate-700 hover:bg-slate-100"
              >
                Làm mới
              </button>
            </div>
          </div>

          {/* Bộ lọc lịch sử chat */}
          <div className="grid gap-3 md:grid-cols-3">
            <div>
              <label className="block text-xs font-medium text-slate-700">
                Lọc theo chức năng AI
              </label>
              <select
                value={historyFilterType}
                onChange={(e) => setHistoryFilterType(e.target.value)}
                className="mt-1 w-full rounded-lg border p-2 text-sm"
              >
                <option value="">Tất cả chức năng</option>
                <option value="semantic_search">Trợ lý Tri thức & Tìm kiếm</option>
                <option value="kinship_explain">Giải thích Quan hệ</option>
                <option value="summarization">Tóm tắt Nội dung</option>
                <option value="recommendation">Đề xuất Liên quan</option>
              </select>
            </div>

            <div>
              <label className="block text-xs font-medium text-slate-700">
                Tìm trong câu hỏi / câu trả lời
              </label>
              <input
                type="text"
                value={historyKeyword}
                onChange={(e) => setHistoryKeyword(e.target.value)}
                placeholder="Nhập từ khóa cần tìm..."
                className="mt-1 w-full rounded-lg border p-2 text-sm"
              />
            </div>

            {isManager && (
              <div className="flex items-end pb-2">
                <label className="flex items-center gap-2 text-sm text-slate-700">
                  <input
                    type="checkbox"
                    checked={onlyMine}
                    onChange={(e) => setOnlyMine(e.target.checked)}
                  />
                  Chỉ hiện lịch sử hỏi đáp của tôi
                </label>
              </div>
            )}
          </div>

          {chatHistoryQuery.isLoading && (
            <p className="text-sm text-slate-600">Đang tải lịch sử chat AI…</p>
          )}
          {chatHistoryQuery.isError && (
            <p className="text-sm text-red-600">{getApiErrorMessage(chatHistoryQuery.error)}</p>
          )}

          {!chatHistoryQuery.isLoading && !historyItems.length && (
            <p className="rounded-lg bg-slate-50 p-5 text-center text-sm text-slate-600">
              Chưa có lịch sử hỏi đáp AI nào phù hợp. Hãy đặt câu hỏi ở các tab bên cạnh để lưu lịch sử.
            </p>
          )}

          <div className="space-y-3">
            {historyItems.map((item) => (
              <article
                key={item.id}
                className="space-y-2 rounded-xl border border-slate-200 bg-slate-50/50 p-4 text-sm"
              >
                <div className="flex flex-wrap items-center justify-between gap-2">
                  <div className="flex flex-wrap items-center gap-2">
                    <span className="rounded-md bg-emerald-100 px-2.5 py-0.5 text-xs font-semibold text-emerald-800">
                      {QUERY_TYPE_LABELS[item.query_type] || item.query_type}
                    </span>
                    <span className="text-xs font-medium text-slate-700">
                      Người hỏi: {item.user_name || "Thành viên"}
                    </span>
                    <span className="text-xs text-slate-500">· {dateTime(item.created_at)}</span>
                  </div>
                  <div className="flex items-center gap-3 text-xs">
                    {item.query_type === "semantic_search" && (
                      <button
                        type="button"
                        onClick={() => {
                          setQueryText(item.question);
                          setActiveTab("search");
                        }}
                        className="font-medium text-emerald-700 underline"
                      >
                        Hỏi lại câu này
                      </button>
                    )}
                    <button
                      type="button"
                      disabled={deleteHistoryMutation.isPending}
                      onClick={() => {
                        if (window.confirm("Xóa bản ghi lịch sử chat này?")) {
                          deleteHistoryMutation.mutate(item.id);
                        }
                      }}
                      className="font-medium text-red-600 hover:underline"
                    >
                      Xóa
                    </button>
                  </div>
                </div>

                <div className="rounded-lg bg-white p-3 border border-slate-200">
                  <p className="font-semibold text-slate-900">Câu hỏi: {item.question}</p>
                  <p className="mt-2 whitespace-pre-line leading-relaxed text-slate-700">
                    {item.answer}
                  </p>
                </div>
              </article>
            ))}
          </div>
        </section>
      )}
    </div>
  );
}
