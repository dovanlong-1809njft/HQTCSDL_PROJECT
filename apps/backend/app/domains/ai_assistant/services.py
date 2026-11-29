import hashlib
import json
import math
import re
from pathlib import Path
from uuid import UUID

from fastapi import HTTPException, status
from google import genai
from google.genai import types
from sqlalchemy.exc import DBAPIError
from sqlalchemy.orm import Session
import time

from app.core.config import (
    GEMINI_API_KEY,
    GEMINI_CHAT_MODEL,
    GEMINI_EMBEDDING_DIM,
    GEMINI_EMBEDDING_MODEL,
)
from app.core.family_access import require_family_access
from app.domains.ai_assistant.repository import (
    clear_stale_knowledge_chunks,
    compute_cosine_similarity,
    delete_ai_chat_message,
    find_relationship_path,
    get_source_document,
    get_source_family,
    list_ai_chat_history,
    list_pending_knowledge_sources,
    recommend_related_family_members,
    save_ai_chat_message,
    semantic_search_chunks,
    update_source_summary_in_chunks,
    upsert_knowledge_chunk,
)
from app.domains.ai_assistant.schemas import (
    AiChatHistoryItem,
    AiChatHistoryResponse,
    ChunkAndIndexRequest,
    ChunkAndIndexResponse,
    CosineTestRequest,
    CosineTestResponse,
    EmbeddingTestResponse,
    IndexedChunkItem,
    RecommendationRequest,
    RecommendationResponse,
    RecommendedMemberItem,
    RelationshipExplainRequest,
    RelationshipExplainResponse,
    RelationshipPathData,
    SemanticSearchHit,
    SemanticSearchRequest,
    SemanticSearchResponse,
    SummarizeRequest,
    SummarizeResponse,
    SyncedSourceSummary,
    SyncPendingRequest,
    SyncPendingResponse,
    UpsertChunkRequest,
    UpsertChunkResponse,
)
from app.domains.identity.models import User

PROMPTS_DIR = Path(__file__).resolve().parent / "prompts"


def get_gemini_client() -> genai.Client:
    if not GEMINI_API_KEY or GEMINI_API_KEY == "replace_with_your_gemini_api_key":
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Chưa cấu hình GEMINI_API_KEY trong file .env.",
        )
    try:
        client = genai.Client(
            api_key=GEMINI_API_KEY,
            http_options=types.HttpOptions(
                timeout=12000,
                retry_options=types.HttpRetryOptions(attempts=1),
            ),
        )
    except Exception:
        client = genai.Client(api_key=GEMINI_API_KEY)
    try:
        import tenacity

        if hasattr(client, "_api_client") and hasattr(client._api_client, "_retry"):
            client._api_client._retry.stop = tenacity.stop_after_attempt(1)
    except Exception:
        pass
    return client


def load_prompt_template(template_name: str) -> str:
    """Đọc nội dung file Prompt Template từ thư mục domains/ai_assistant/prompts/."""
    prompt_path = PROMPTS_DIR / template_name
    if not prompt_path.is_file():
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Không tìm thấy file Prompt Template: {template_name}",
        )
    return prompt_path.read_text(encoding="utf-8")


def split_text_into_sentence_chunks(
    text_content: str,
    *,
    sentences_per_chunk: int = 3,
    max_chars: int = 1200,
    title: str | None = None,
) -> list[str]:
    """
    Pipeline Cắt đoạn (Chunking):
    Tách văn bản dài từ bài viết (community.Posts) hoặc tư liệu di sản (heritage.Items)
    thành các đoạn ngắn khoảng 3-4 câu (tối đa max_chars ký tự mỗi đoạn).
    """
    cleaned = re.sub(r"\s+", " ", (text_content or "").strip())
    if not cleaned:
        return []

    raw_sentences = [
        s.strip()
        for s in re.split(r"(?<=[.!?…;])\s+|\n+", cleaned)
        if s and s.strip()
    ]
    if not raw_sentences:
        raw_sentences = [cleaned]

    chunks: list[str] = []
    current_group: list[str] = []
    current_len = 0
    prefix = f"[{title.strip()}] " if title and title.strip() else ""

    for sentence in raw_sentences:
        sentence_len = len(sentence)
        would_exceed_chars = (
            current_group and (current_len + 1 + sentence_len + len(prefix) > max_chars)
        )
        would_exceed_sentences = len(current_group) >= sentences_per_chunk

        if would_exceed_chars or would_exceed_sentences:
            body = " ".join(current_group).strip()
            chunk_str = f"{prefix}{body}" if prefix and not body.startswith(title.strip()) else body
            chunks.append(chunk_str[:2000])
            current_group = [sentence]
            current_len = sentence_len
        else:
            current_group.append(sentence)
            current_len += (1 if current_len > 0 else 0) + sentence_len

    if current_group:
        body = " ".join(current_group).strip()
        chunk_str = f"{prefix}{body}" if prefix and not body.startswith(title.strip()) else body
        chunks.append(chunk_str[:2000])

    return chunks


def _local_vietnamese_embedding(text_content: str, dim: int = GEMINI_EMBEDDING_DIM) -> list[float]:
    """
    Tính Vector ngữ nghĩa tiếng Việt cục bộ (L2-normalized Feature Hashing trên từ đơn,
    cụm 2 từ và n-gram ký tự) làm phương án dự phòng khi Google Gemini Embedding API
    bị giới hạn quota (429) hoặc quá tải (503).
    """
    vec = [0.0] * dim
    normalized = re.sub(r"[^\w\s]", " ", (text_content or "").lower())
    tokens = [w for w in normalized.split() if w]
    features: list[tuple[str, float]] = []
    for idx, tok in enumerate(tokens):
        features.append((f"w:{tok}", 2.0))
        if idx + 1 < len(tokens):
            features.append((f"bi:{tok}_{tokens[idx + 1]}", 2.5))
        if len(tok) >= 3:
            for j in range(len(tok) - 2):
                features.append((f"c3:{tok[j:j + 3]}", 0.6))
    if not features:
        features = [("empty", 1.0)]
    for feat, weight in features:
        digest = hashlib.md5(feat.encode("utf-8")).digest()
        bucket = int.from_bytes(digest[:4], "little") % dim
        sign = 1.0 if (digest[4] & 1) == 0 else -1.0
        vec[bucket] += sign * weight
    norm = math.sqrt(sum(v * v for v in vec)) or 1.0
    return [round(v / norm, 6) for v in vec]


def generate_embedding(text_content: str) -> list[float]:
    """Gọi Google Gemini API để chuyển 1 đoạn văn bản thành Vector."""
    vectors = generate_embeddings_batch([text_content.strip()])
    return vectors[0]


def generate_embeddings_batch(texts: list[str]) -> list[list[float]]:
    """Gửi toàn bộ danh sách các đoạn văn bản trong 1 lần gọi API duy nhất để tiết kiệm RPM."""
    if not texts:
        return []
    cleaned_texts = [t.strip() for t in texts if t and t.strip()]
    if not cleaned_texts:
        return []
    client = get_gemini_client()
    embedding_models: list[str] = []
    for em in (GEMINI_EMBEDDING_MODEL, "gemini-embedding-001", "gemini-embedding-2"):
        if em and em not in embedding_models:
            embedding_models.append(em)

    last_exc: Exception | None = None
    for model_name in embedding_models:
        try:
            response = client.models.embed_content(
                model=model_name,
                contents=cleaned_texts,
                config=types.EmbedContentConfig(
                    output_dimensionality=GEMINI_EMBEDDING_DIM,
                ),
            )
            if response.embeddings and len(response.embeddings) == len(cleaned_texts):
                return [[round(float(v), 6) for v in emb.values] for emb in response.embeddings]
        except Exception as exc:
            last_exc = exc
            time.sleep(0.5)
            continue

    raise HTTPException(
        status_code=status.HTTP_502_BAD_GATEWAY,
        detail=f"Lỗi khi gọi Gemini Embedding API ({GEMINI_EMBEDDING_MODEL}): {last_exc}",
    ) from last_exc


FALLBACK_CHAT_MODELS: tuple[str, ...] = (
    "gemini-3.8-flash",
    "gemini-3.5-flash-lite",
    "gemini-3.5-flash",
    "gemini-3.1-flash-lite",
    "gemini-2.5-flash",
    "gemini-2.5-flash-lite",
    "gemini-3.7-flash",
    "gemini-3.6-flash",
)


def generate_gemini_answer(prompt: str, fallback_text: str | None = None) -> str:
    """
    Cách 1 (Model Failover): Ưu tiên gọi model chính (gemini-3.8-flash). Khi cụm máy chủ
    của model chính bị quá tải (503 UNAVAILABLE / 429), lập tức chuyển tiếp (failover)
    sang các model Gemini khả dụng khác trên cùng API Key (gemini-3.5-flash-lite,
    gemini-3.5-flash, gemini-3.1-flash-lite, gemini-2.5-flash...) để luôn có câu trả lời
    và bản tóm tắt toàn bài thật từ Gemini mà không bị nghẽn.
    """
    client = get_gemini_client()
    primary_model = (GEMINI_CHAT_MODEL or "gemini-3.8-flash").strip()

    candidate_models: list[str] = [primary_model]
    for m in FALLBACK_CHAT_MODELS:
        if m not in candidate_models:
            candidate_models.append(m)

    config_standard = types.GenerateContentConfig(
        max_output_tokens=4096,
        temperature=0.3,
    )

    last_exc: Exception | None = None
    for model_name in candidate_models:
        try:
            response = client.models.generate_content(
                model=model_name,
                contents=prompt,
                config=config_standard,
            )
            answer = (response.text or "").strip()
            if answer:
                return answer
        except Exception as exc:
            last_exc = exc
            err_msg = str(exc)
            if any(k in err_msg for k in ("503", "UNAVAILABLE", "429", "RESOURCE_EXHAUSTED", "404", "NOT_FOUND")):
                time.sleep(0.4)
                continue
            continue

    err_str = str(last_exc) if last_exc else "Không nhận được phản hồi văn bản từ Gemini."
    if fallback_text and any(k in err_str for k in ("503", "UNAVAILABLE", "429", "RESOURCE_EXHAUSTED")):
        return fallback_text

    raise HTTPException(
        status_code=status.HTTP_502_BAD_GATEWAY,
        detail=f"Lỗi khi gọi Gemini Chat API ({primary_model}): {err_str}",
    ) from last_exc


def _call_gemini_with_fallback(prompt: str, fallback_text: str) -> str:
    try:
        return generate_gemini_answer(prompt, fallback_text=fallback_text)
    except TypeError:
        return generate_gemini_answer(prompt)


# =====================================================================
# Tuần 1 Services
# =====================================================================
def test_embedding_service(text_content: str) -> EmbeddingTestResponse:
    vector = generate_embedding(text_content)
    return EmbeddingTestResponse(
        model=GEMINI_EMBEDDING_MODEL,
        dimensions=len(vector),
        preview_first_5=vector[:5],
        embedding_json=json.dumps(vector),
    )


def test_sql_cosine_service(payload: CosineTestRequest, db: Session) -> CosineTestResponse:
    vec_a = generate_embedding(payload.text_a)
    vec_b = generate_embedding(payload.text_b)
    score = compute_cosine_similarity(db, json.dumps(vec_a), json.dumps(vec_b))
    return CosineTestResponse(
        text_a=payload.text_a,
        text_b=payload.text_b,
        dimensions=len(vec_a),
        cosine_similarity=score,
    )


def embed_and_upsert_chunk_service(
    payload: UpsertChunkRequest,
    actor: User | None,
    db: Session,
) -> UpsertChunkResponse:
    if actor is not None:
        require_family_access(db, actor, payload.family_id, manage=True)
        source_family = get_source_family(db, payload.source_type, payload.source_id)
        if source_family is None:
            raise HTTPException(404, "Không tìm thấy dữ liệu nguồn để lập chỉ mục.")
        if str(source_family).lower() != str(payload.family_id).lower():
            raise HTTPException(403, "Dữ liệu nguồn không thuộc gia đình đã chọn.")
    vector = generate_embedding(payload.chunk_text)
    saved = upsert_knowledge_chunk(
        db,
        family_id=payload.family_id,
        source_type=payload.source_type,
        source_id=payload.source_id,
        chunk_index=payload.chunk_index,
        chunk_text=payload.chunk_text,
        embedding_json=json.dumps(vector),
        summary_text=payload.summary_text,
    )
    return UpsertChunkResponse(
        chunk_id=UUID(saved["chunk_id"]),
        action_taken=saved["action_taken"],
        dimensions=len(vector),
    )


# =====================================================================
# Tuần 2 Services (Đã vá RBAC + Cô lập FamilyId)
# =====================================================================
def chunk_and_index_source_service(
    payload: ChunkAndIndexRequest,
    db: Session,
    actor: User | None = None,
) -> ChunkAndIndexResponse:
    if actor is not None:
        require_family_access(db, actor, payload.family_id, manage=True)
        source_family = get_source_family(db, payload.source_type, payload.source_id)
        if source_family is None:
            raise HTTPException(status.HTTP_404_NOT_FOUND, "Không tìm thấy dữ liệu nguồn để lập chỉ mục.")
        if str(source_family).lower() != str(payload.family_id).lower():
            raise HTTPException(status.HTTP_403_FORBIDDEN, "Dữ liệu nguồn không thuộc gia đình đã chọn.")

    chunks = split_text_into_sentence_chunks(
        payload.content,
        sentences_per_chunk=payload.sentences_per_chunk,
        title=payload.title,
    )
    if not chunks:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail="Nội dung văn bản không hợp lệ hoặc rỗng sau khi cắt đoạn.",
        )

    vectors = generate_embeddings_batch(chunks)
    indexed_items: list[IndexedChunkItem] = []

    for idx, (chunk_text, vector) in enumerate(zip(chunks, vectors)):
        saved = upsert_knowledge_chunk(
            db,
            family_id=payload.family_id,
            source_type=payload.source_type,
            source_id=payload.source_id,
            chunk_index=idx,
            chunk_text=chunk_text,
            embedding_json=json.dumps(vector),
            summary_text=payload.summary_text if idx == 0 else None,
            auto_commit=False,
        )
        indexed_items.append(
            IndexedChunkItem(
                chunk_id=UUID(saved["chunk_id"]),
                chunk_index=idx,
                chunk_text=chunk_text,
                action_taken=saved["action_taken"],
                dimensions=len(vector),
            )
        )

    deleted_stale = clear_stale_knowledge_chunks(
        db,
        source_type=payload.source_type,
        source_id=payload.source_id,
        keep_chunk_count=len(chunks),
        auto_commit=True,
    )

    return ChunkAndIndexResponse(
        family_id=payload.family_id,
        source_type=payload.source_type,
        source_id=payload.source_id,
        total_chunks=len(indexed_items),
        deleted_stale_chunks=deleted_stale,
        chunks=indexed_items,
    )


def sync_pending_knowledge_service(
    payload: SyncPendingRequest,
    db: Session,
    actor: User | None = None,
) -> SyncPendingResponse:
    if actor is not None:
        if payload.family_id is not None:
            require_family_access(db, actor, payload.family_id, manage=True)
        elif actor.role != "admin":
            raise HTTPException(
                status.HTTP_403_FORBIDDEN,
                "Chỉ quản trị viên hệ thống mới được đồng bộ toàn bộ các gia đình cùng lúc.",
            )

    pending_sources = list_pending_knowledge_sources(
        db,
        family_id=payload.family_id,
        limit=payload.limit,
    )
    summaries: list[SyncedSourceSummary] = []
    total_chunks = 0

    prepared: list[tuple[dict, list[str]]] = []
    all_chunks: list[str] = []
    for src in pending_sources:
        src_chunks = split_text_into_sentence_chunks(
            str(src["RawContent"]),
            sentences_per_chunk=payload.sentences_per_chunk,
            title=src.get("Title"),
        )
        if src_chunks:
            prepared.append((src, src_chunks))
            all_chunks.extend(src_chunks)

    all_vectors = generate_embeddings_batch(all_chunks) if all_chunks else []
    offset = 0

    for src, src_chunks in prepared:
        fam_id = UUID(str(src["FamilyId"]))
        s_type = str(src["SourceType"])
        s_id = UUID(str(src["SourceId"]))
        src_vectors = all_vectors[offset : offset + len(src_chunks)]
        offset += len(src_chunks)

        for idx, (chunk_text, vector) in enumerate(zip(src_chunks, src_vectors)):
            upsert_knowledge_chunk(
                db,
                family_id=fam_id,
                source_type=s_type,
                source_id=s_id,
                chunk_index=idx,
                chunk_text=chunk_text,
                embedding_json=json.dumps(vector),
                summary_text=None,
                auto_commit=False,
            )

        clear_stale_knowledge_chunks(
            db,
            source_type=s_type,
            source_id=s_id,
            keep_chunk_count=len(src_chunks),
            auto_commit=True,
        )
        total_chunks += len(src_chunks)
        summaries.append(
            SyncedSourceSummary(
                source_type=s_type,
                source_id=s_id,
                title=str(src.get("Title") or ""),
                chunks_indexed=len(src_chunks),
            )
        )

    return SyncPendingResponse(
        sources_processed=len(summaries),
        total_chunks_upserted=total_chunks,
        items=summaries,
    )


def semantic_search_service(
    payload: SemanticSearchRequest,
    db: Session,
    actor: User | None = None,
) -> SemanticSearchResponse:
    if actor is not None:
        require_family_access(db, actor, payload.family_id, manage=False)

    query_vector = generate_embedding(payload.query)
    raw_rows = semantic_search_chunks(
        db,
        family_id=payload.family_id,
        query_vector_json=json.dumps(query_vector),
        top_k=payload.top_k,
        min_score=payload.min_score,
        source_type=payload.source_type,
    )
    if not raw_rows and payload.min_score > -1.0:
        raw_rows = semantic_search_chunks(
            db,
            family_id=payload.family_id,
            query_vector_json=json.dumps(query_vector),
            top_k=payload.top_k,
            min_score=-1.0,
            source_type=payload.source_type,
        )

    hits = [
        SemanticSearchHit(
            chunk_id=UUID(str(r["ChunkId"])),
            family_id=UUID(str(r["FamilyId"])),
            source_type=str(r["SourceType"]),
            source_id=UUID(str(r["SourceId"])),
            source_title=str(r.get("SourceTitle") or ""),
            chunk_index=int(r["ChunkIndex"]),
            chunk_text=str(r["ChunkText"]),
            summary_text=r.get("SummaryText"),
            similarity_score=float(r["SimilarityScore"]),
            updated_at=r.get("UpdatedAt"),
        )
        for r in raw_rows
    ]

    ai_answer: str | None = None
    prompt_used: str | None = None
    chat_message_id: UUID | None = None

    if payload.generate_answer:
        template = load_prompt_template("knowledge_assistant.txt")
        if hits:
            context_lines = [
                f"[Đoạn #{idx + 1} | Nguồn: {h.source_title} ({h.source_type}) | "
                f"Cosine Similarity: {h.similarity_score:.4f}]\n{h.chunk_text}"
                for idx, h in enumerate(hits)
            ]
            chunks_context = "\n\n".join(context_lines)
            bullet_lines = [
                f"- Theo tư liệu \"{h.source_title}\" ({h.source_type}, độ tương đồng {h.similarity_score * 100:.1f}%): {h.chunk_text}"
                for h in hits
            ]
            sql_fallback = (
                f"Dựa trên tư liệu dòng họ truy xuất từ SQL Server cho câu hỏi \"{payload.query}\":\n\n"
                + "\n\n".join(bullet_lines)
            )
        else:
            chunks_context = "(Không tìm thấy đoạn tư liệu nào vượt ngưỡng tương đồng ngữ nghĩa trong CSDL)"
            sql_fallback = (
                "Chưa có đoạn tư liệu nào trong CSDL của gia đình này được đồng bộ Vector. "
                "Bạn hãy bấm nút 'Đồng bộ Vector AI' ở góc trên bên phải rồi thử hỏi lại nhé."
            )

        prompt_used = template.format(
            retrieved_chunks_context=chunks_context,
            user_question=payload.query,
        )
        ai_answer = _call_gemini_with_fallback(prompt_used, sql_fallback)

        effective_user_id = actor.id if actor is not None else payload.user_id
        if effective_user_id is not None:
            ref_ids = json.dumps([str(h.source_id) for h in hits])
            chat_message_id = save_ai_chat_message(
                db,
                family_id=payload.family_id,
                user_id=effective_user_id,
                query_type="semantic_search",
                question=payload.query,
                answer=ai_answer,
                referenced_source_ids_json=ref_ids,
            )

    return SemanticSearchResponse(
        family_id=payload.family_id,
        query=payload.query,
        top_k=payload.top_k,
        total_matches=len(hits),
        matches=hits,
        ai_answer=ai_answer,
        prompt_used=prompt_used,
        chat_message_id=chat_message_id,
    )


def explain_relationship_service(
    payload: RelationshipExplainRequest,
    db: Session,
    actor: User | None = None,
) -> RelationshipExplainResponse:
    if actor is not None:
        require_family_access(db, actor, payload.family_id, manage=False)
        for mid in (payload.member_a_id, payload.member_b_id):
            member_family = get_source_family(db, "member", mid)
            if member_family is None:
                raise HTTPException(status.HTTP_404_NOT_FOUND, "Thành viên không tồn tại trong gia phả.")
            if str(member_family).lower() != str(payload.family_id).lower():
                raise HTTPException(
                    status.HTTP_403_FORBIDDEN,
                    "Thành viên được chọn không thuộc gia đình hiện tại.",
                )

    try:
        row = find_relationship_path(
            db,
            member_a_id=payload.member_a_id,
            member_b_id=payload.member_b_id,
        )
    except DBAPIError as exc:
        db.rollback()
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Một hoặc cả hai thành viên không tồn tại trong gia phả.",
        ) from exc

    if row is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Không tìm thấy dữ liệu thành viên để tra cứu quan hệ.",
        )

    raw_senior = row.get("IsBBranchSenior")
    is_b_senior: bool | None = bool(raw_senior) if raw_senior is not None else None

    path_data = RelationshipPathData(
        member_a_id=UUID(str(row["MemberAId"])),
        member_a_name=str(row["MemberAName"]),
        member_a_birth_date=row.get("MemberABirthDate"),
        member_a_gender=row.get("MemberAGender"),
        member_a_branch_name=row.get("MemberABranchName"),
        member_b_id=UUID(str(row["MemberBId"])),
        member_b_name=str(row["MemberBName"]),
        member_b_birth_date=row.get("MemberBBirthDate"),
        member_b_gender=row.get("MemberBGender"),
        member_b_branch_name=row.get("MemberBBranchName"),
        relationship_category=str(row["RelationshipCategory"]),
        common_ancestor_id=UUID(str(row["CommonAncestorId"])) if row.get("CommonAncestorId") else None,
        common_ancestor_name=row.get("CommonAncestorName"),
        depth_from_ancestor_to_a=row.get("DepthFromAncestorToA"),
        depth_from_ancestor_to_b=row.get("DepthFromAncestorToB"),
        total_generation_distance=row.get("TotalGenerationDistance"),
        lineage_side=row.get("LineageSide"),
        is_b_branch_senior=is_b_senior,
        path_from_ancestor_to_a=str(row.get("PathFromAncestorToA") or row["MemberAName"]),
        path_from_ancestor_to_b=str(row.get("PathFromAncestorToB") or row["MemberBName"]),
        suggested_kinship=str(row["SuggestedKinship"]),
    )

    gender_labels = {"male": "Nam", "female": "Nữ", "other": "Khác"}
    lineage_labels = {
        "paternal": "Bên Nội (paternal — nút cha là Nam)",
        "maternal": "Bên Ngoại (maternal — nút mẹ là Nữ)",
        "direct": "Trực hệ (direct)",
        "marriage": "Hôn nhân trực tiếp (marriage)",
        "affinal": "Thông gia / Dâu rể (affinal)",
        "unknown": "Chưa xác định",
    }
    seniority_label = (
        "Nhánh B vai Trên / Lớn hơn nhánh A (IsBBranchSenior = 1)"
        if path_data.is_b_branch_senior is True
        else "Nhánh B vai Dưới / Nhỏ hơn nhánh A (IsBBranchSenior = 0)"
        if path_data.is_b_branch_senior is False
        else "Không áp dụng / Cùng bậc hoặc chưa phân định"
    )

    template = load_prompt_template("relationship_explanation.txt")
    user_question = (
        payload.question
        or f"Giải thích quan hệ họ hàng và cách xưng hô giữa {path_data.member_a_name} và {path_data.member_b_name}."
    )

    prompt_used = template.format(
        member_a_name=path_data.member_a_name,
        member_a_birth_date=str(path_data.member_a_birth_date or "Chưa rõ"),
        member_a_gender=gender_labels.get(str(path_data.member_a_gender or ""), "Chưa rõ"),
        member_a_branch=str(path_data.member_a_branch_name or "Chưa phân nhánh"),
        member_b_name=path_data.member_b_name,
        member_b_birth_date=str(path_data.member_b_birth_date or "Chưa rõ"),
        member_b_gender=gender_labels.get(str(path_data.member_b_gender or ""), "Chưa rõ"),
        member_b_branch=str(path_data.member_b_branch_name or "Chưa phân nhánh"),
        relationship_category=path_data.relationship_category,
        common_ancestor_name=str(path_data.common_ancestor_name or "Không áp dụng / Qua hôn nhân"),
        depth_a=str(path_data.depth_from_ancestor_to_a if path_data.depth_from_ancestor_to_a is not None else "N/A"),
        depth_b=str(path_data.depth_from_ancestor_to_b if path_data.depth_from_ancestor_to_b is not None else "N/A"),
        total_generation_distance=str(
            path_data.total_generation_distance if path_data.total_generation_distance is not None else "N/A"
        ),
        lineage_side=lineage_labels.get(str(path_data.lineage_side or ""), str(path_data.lineage_side or "Chưa rõ")),
        is_b_branch_senior=seniority_label,
        path_to_a=path_data.path_from_ancestor_to_a,
        path_to_b=path_data.path_from_ancestor_to_b,
        suggested_kinship=path_data.suggested_kinship,
        user_question=user_question,
    )

    sql_fallback = (
        f"Theo dữ liệu Bảng bao đóng từ SQL Server:\n"
        f"- Mối quan hệ giữa {path_data.member_a_name} và {path_data.member_b_name}: {path_data.suggested_kinship}.\n"
        f"- Tổ tiên chung gần nhất: {path_data.common_ancestor_name or 'Quan hệ qua hôn nhân'}.\n"
        f"- Đường đi phả hệ tới {path_data.member_a_name}: {path_data.path_from_ancestor_to_a}.\n"
        f"- Đường đi phả hệ tới {path_data.member_b_name}: {path_data.path_from_ancestor_to_b}."
    )
    ai_explanation = _call_gemini_with_fallback(prompt_used, sql_fallback)

    chat_message_id: UUID | None = None
    effective_user_id = actor.id if actor is not None else payload.user_id
    if effective_user_id is not None:
        refs = json.dumps([str(path_data.member_a_id), str(path_data.member_b_id)])
        chat_message_id = save_ai_chat_message(
            db,
            family_id=payload.family_id,
            user_id=effective_user_id,
            query_type="kinship_explain",
            question=user_question,
            answer=ai_explanation,
            referenced_source_ids_json=refs,
        )

    return RelationshipExplainResponse(
        relationship_path=path_data,
        ai_explanation=ai_explanation,
        prompt_used=prompt_used,
        chat_message_id=chat_message_id,
    )


def summarize_content_service(
    payload: SummarizeRequest,
    db: Session,
    actor: User | None = None,
) -> SummarizeResponse:
    if actor is not None:
        require_family_access(db, actor, payload.family_id, manage=False)

    title = (payload.title or "").strip()
    content = (payload.content or "").strip()

    if not content:
        if payload.source_type and payload.source_id:
            try:
                doc = get_source_document(
                    db,
                    family_id=payload.family_id,
                    source_type=payload.source_type,
                    source_id=payload.source_id,
                )
            except DBAPIError as exc:
                db.rollback()
                raise HTTPException(
                    status.HTTP_422_UNPROCESSABLE_ENTITY,
                    "Loại nguồn tư liệu không hợp lệ.",
                ) from exc

            if doc is None:
                raise HTTPException(
                    status.HTTP_404_NOT_FOUND,
                    "Không tìm thấy tư liệu hoặc bài viết cần tóm tắt trong gia đình này.",
                )
            title = title or str(doc.get("Title") or "Tư liệu gia đình")
            content = str(doc.get("Content") or "").strip()
        else:
            raise HTTPException(
                status.HTTP_422_UNPROCESSABLE_ENTITY,
                "Cần cung cấp nội dung văn bản (content) hoặc mã tư liệu (source_type + source_id).",
            )

    if not content:
        raise HTTPException(
            status.HTTP_422_UNPROCESSABLE_ENTITY,
            "Tư liệu được chọn không có nội dung văn bản để tóm tắt.",
        )

    template = load_prompt_template("summarize_content.txt")
    prompt = template.format(
        title=title or "Tư liệu dòng họ",
        content=content,
        max_sentences=payload.max_sentences,
    )
    summary = generate_gemini_answer(prompt)

    updated_chunks = 0
    if payload.save_to_chunks and payload.source_type and payload.source_id:
        updated_chunks = update_source_summary_in_chunks(
            db,
            family_id=payload.family_id,
            source_type=payload.source_type,
            source_id=payload.source_id,
            summary_text=summary,
        )

    chat_message_id: UUID | None = None
    if actor is not None:
        refs = json.dumps([str(payload.source_id)]) if payload.source_id else None
        chat_message_id = save_ai_chat_message(
            db,
            family_id=payload.family_id,
            user_id=actor.id,
            query_type="summarization",
            question=f"Tóm tắt tư liệu: {title}",
            answer=summary,
            referenced_source_ids_json=refs,
        )

    return SummarizeResponse(
        family_id=payload.family_id,
        source_type=payload.source_type,
        source_id=payload.source_id,
        title=title or "Tư liệu dòng họ",
        summary=summary,
        updated_chunks=updated_chunks,
        chat_message_id=chat_message_id,
    )


def recommend_related_service(
    payload: RecommendationRequest,
    db: Session,
    actor: User | None = None,
) -> RecommendationResponse:
    if actor is not None:
        require_family_access(db, actor, payload.family_id, manage=False)

    try:
        member_rows = recommend_related_family_members(
            db,
            family_id=payload.family_id,
            anchor_member_id=payload.member_id,
            top_k=payload.top_k,
        )
    except DBAPIError as exc:
        db.rollback()
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Không tìm thấy hồ sơ thành viên trong gia đình này.",
        ) from exc

    db_synthesized_query = (
        str(member_rows[0].get("SynthesizedQuery") or "").strip()
        if member_rows
        else ""
    )
    synthesized_query = (
        payload.topic_query.strip()
        if payload.topic_query and payload.topic_query.strip()
        else db_synthesized_query or "Truyền thống lịch sử, nghề nghiệp và sự kiện dòng họ"
    )

    related_members = [
        RecommendedMemberItem(
            member_id=UUID(str(m["MemberId"])),
            full_name=str(m["FullName"]),
            birth_date=m.get("BirthDate"),
            location=m.get("Location"),
            branch_name=m.get("BranchName"),
            latest_position=m.get("LatestPosition"),
            latest_company=m.get("LatestCompany"),
            latest_institution=m.get("LatestInstitution"),
            match_reason=str(m["MatchReason"]),
        )
        for m in member_rows
    ]

    query_vector = generate_embedding(synthesized_query)
    raw_chunks = semantic_search_chunks(
        db,
        family_id=payload.family_id,
        query_vector_json=json.dumps(query_vector),
        top_k=payload.top_k,
        min_score=payload.min_score,
        source_type=None,
    )
    related_resources = [
        SemanticSearchHit(
            chunk_id=UUID(str(r["ChunkId"])),
            family_id=UUID(str(r["FamilyId"])),
            source_type=str(r["SourceType"]),
            source_id=UUID(str(r["SourceId"])),
            source_title=str(r.get("SourceTitle") or ""),
            chunk_index=int(r["ChunkIndex"]),
            chunk_text=str(r["ChunkText"]),
            summary_text=r.get("SummaryText"),
            similarity_score=float(r["SimilarityScore"]),
            updated_at=r.get("UpdatedAt"),
        )
        for r in raw_chunks
    ]

    member_names = ", ".join(m.full_name for m in related_members[:3]) or "chưa có"
    resource_titles = ", ".join(dict.fromkeys(r.source_title for r in related_resources)) or "chưa có"
    ai_note = (
        f"Kết quả từ Stored Procedure đề xuất kết nối với các thành viên ({member_names}) "
        f"và các tư liệu tương đồng ngữ nghĩa ({resource_titles})."
    )

    if actor is not None:
        refs = json.dumps(
            [str(m.member_id) for m in related_members]
            + [str(r.source_id) for r in related_resources]
        )
        save_ai_chat_message(
            db,
            family_id=payload.family_id,
            user_id=actor.id,
            query_type="recommendation",
            question=f"Đề xuất liên quan theo chủ đề: {synthesized_query}",
            answer=ai_note,
            referenced_source_ids_json=refs,
        )

    return RecommendationResponse(
        family_id=payload.family_id,
        anchor_member_id=payload.member_id,
        synthesized_query=synthesized_query,
        related_members=related_members,
        related_resources=related_resources,
        ai_recommendation_note=ai_note,
    )


def list_chat_history_service(
    family_id: UUID,
    db: Session,
    actor: User,
    *,
    query_type: str | None = None,
    only_mine: bool = False,
    limit: int = 50,
) -> AiChatHistoryResponse:
    require_family_access(db, actor, family_id, manage=False)
    is_manager = actor.role in ("admin", "family_head")
    filter_user_id = actor.id if (only_mine or not is_manager) else None
    rows = list_ai_chat_history(
        db,
        family_id=family_id,
        query_type=query_type,
        user_id=filter_user_id,
        limit=limit,
    )
    items: list[AiChatHistoryItem] = []
    for r in rows:
        raw_refs = r.get("ReferencedSourceIds")
        parsed_refs: list[str] = []
        if raw_refs:
            try:
                loaded = json.loads(raw_refs)
                if isinstance(loaded, list):
                    parsed_refs = [str(x) for x in loaded]
            except Exception:
                parsed_refs = []
        items.append(
            AiChatHistoryItem(
                id=UUID(str(r["Id"])),
                family_id=UUID(str(r["FamilyId"])),
                family_name=r.get("FamilyName"),
                user_id=UUID(str(r["UserId"])),
                user_name=r.get("UserName") or "Thành viên",
                query_type=str(r.get("QueryType") or "semantic_search"),
                question=str(r.get("Question") or ""),
                answer=str(r.get("Answer") or ""),
                referenced_source_ids=parsed_refs,
                created_at=r["CreatedAt"],
            )
        )
    return AiChatHistoryResponse(
        family_id=family_id,
        total=len(items),
        items=items,
    )


def delete_chat_history_service(
    message_id: UUID,
    db: Session,
    actor: User,
) -> None:
    is_manager = actor.role in ("admin", "family_head")
    deleted = delete_ai_chat_message(
        db,
        message_id=message_id,
        actor_id=actor.id,
        is_manager=is_manager,
    )
    if not deleted:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Không tìm thấy lịch sử chat hoặc bạn không có quyền xóa bản ghi này.",
        )
