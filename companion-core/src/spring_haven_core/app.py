from __future__ import annotations

import base64
import binascii
import asyncio
import hmac
import ipaddress
import json
import logging
import socket
from typing import Any
from urllib.parse import urlparse

from aiohttp import ClientSession, ClientTimeout, web

from . import home_association, home_exchange, home_lines
from .beats import BeatConfigurationError, BeatLibrary
from .config import CoreConfig
from .document_import import DocumentImportError, extract_document, extract_web_document
from .memory import HeartloomStore, MemoryStoreError
from .orchestration import ConversationOrchestrator
from .provider import OpenAICompatibleProvider, ProviderError
from .provider_settings import ProviderConfigurationError, ProviderSettingsStore
from .roles import RoleConfigurationError, RoleRegistry
from .rag import KnowledgeRagStore, RagStoreError
from .service import CompanionService, RequestValidationError


LOGGER = logging.getLogger("spring_haven_core")
PROTOCOL_VERSION = 2
CONFIG_KEY = web.AppKey("config", CoreConfig)
ROLES_KEY = web.AppKey("roles", RoleRegistry)
SERVICE_KEY = web.AppKey("service", CompanionService)
ORCHESTRATOR_KEY = web.AppKey("orchestrator", ConversationOrchestrator)
PROVIDER_SETTINGS_KEY = web.AppKey("provider_settings", ProviderSettingsStore)
MAINTENANCE_TASK_KEY = web.AppKey("maintenance_task", asyncio.Task)
LIFE_TASK_KEY = web.AppKey("life_task", asyncio.Task)


def build_app(
    config: CoreConfig,
    roles: RoleRegistry,
    service: CompanionService | None = None,
) -> web.Application:
    if not str(config.api_key).strip():
        # CoreConfig.load 会强制非空密钥；这里兜底防止绕过 load 的调用方裸跑无鉴权服务。
        raise ValueError("companion core api key is required")
    owns_runtime = service is None
    if service is None:
        provider_settings = ProviderSettingsStore(
            config,
            config.provider_settings_path,
            config.provider_credential_path,
        )
        provider = OpenAICompatibleProvider(config, provider_settings)
        # ADR-016:节拍内容可选;坏内容在启动时炸(fail loud),与 roles 同纪律
        beats = BeatLibrary.load_dir(config.beats_path, roles.ids())
        runtime = CompanionService(
            roles,
            provider,
            HeartloomStore(config.memory_db_path, roles.ids()),
            KnowledgeRagStore(config.rag_db_path, provider, roles.ids()),
            memory_recall_limit=config.memory_recall_limit,
            memory_recent_messages=config.memory_recent_messages,
            memory_organizer_enabled=config.memory_organizer_enabled,
            memory_organizer_max_entries=config.memory_organizer_max_entries,
            memory_rerank_enabled=config.memory_rerank_enabled,
            weather_location=config.weather_location,
            state_truth_source=config.state_truth_source,
            beats=beats,
        )
    else:
        runtime = service
        provider_settings = getattr(runtime.provider, "settings", None)
    orchestrator = ConversationOrchestrator(roles, runtime)

    @web.middleware
    async def security(request: web.Request, handler):
        supplied = request.headers.get("X-API-Key", "")
        # header 可能含非 ASCII（latin-1 解码），直接字符串比较会抛 TypeError；
        # 统一编码为 bytes 后比较，任何异常输入都落到 401。
        if not hmac.compare_digest(
            supplied.encode("utf-8", "replace"),
            str(config.api_key).encode("utf-8"),
        ):
            return _error(401, "authentication failed", retryable=False)
        response: web.StreamResponse = await handler(request)
        response.headers["Cache-Control"] = "no-store"
        response.headers["X-Content-Type-Options"] = "nosniff"
        return response

    app = web.Application(client_max_size=28_000_000, middlewares=[security])
    app[CONFIG_KEY] = config
    app[ROLES_KEY] = roles
    app[SERVICE_KEY] = runtime
    app[ORCHESTRATOR_KEY] = orchestrator
    if isinstance(provider_settings, ProviderSettingsStore):
        app[PROVIDER_SETTINGS_KEY] = provider_settings
    app.router.add_get("/health", _health)
    app.router.add_post("/chat", _chat)
    app.router.add_post("/orchestrate", _orchestrate)
    app.router.add_get("/provider/status", _provider_status)
    app.router.add_post("/provider/config", _provider_config)
    app.router.add_get("/providers/status", _provider_status)
    app.router.add_post("/providers/config", _provider_profile_config)
    app.router.add_post("/providers/fallbacks", _provider_fallback_config)
    app.router.add_post("/providers/diagnose", _provider_diagnose)
    app.router.add_post("/home/dialogue", _home_dialogue)
    app.router.add_post("/home/memories", _home_memories)
    app.router.add_post("/home/recollection", _home_recollection)
    app.router.add_get("/network/proxy", _network_proxy_status)
    app.router.add_post("/network/proxy", _network_proxy_config)
    app.router.add_post("/vision/analyze", _vision_analyze)
    app.router.add_post("/audio/transcribe", _audio_transcribe)
    app.router.add_post("/audio/speech", _audio_speech)
    app.router.add_get("/rag/status", _rag_status)
    app.router.add_post("/rag/config", _rag_config)
    app.router.add_get("/rag/documents", _rag_documents)
    app.router.add_post("/rag/documents", _rag_put_document)
    app.router.add_post("/rag/documents/batch", _rag_batch_documents)
    app.router.add_get("/rag/documents/{document_id}", _rag_get_document)
    app.router.add_delete("/rag/documents/{document_id}", _rag_delete_document)
    app.router.add_post("/rag/import", _rag_import_document)
    app.router.add_post("/rag/import-url", _rag_import_url)
    app.router.add_post("/rag/search", _rag_search)
    app.router.add_post("/rag/reindex", _rag_reindex)
    app.router.add_get("/memory/status", _memory_status)
    app.router.add_get("/memory/entries", _memory_entries)
    app.router.add_get("/memory/graph", _memory_graph)
    app.router.add_get("/heartloom/graph", _heartloom_graph)
    app.router.add_post("/memory/entries", _memory_put)
    app.router.add_delete("/memory/entries/{memory_id}", _memory_delete)
    app.router.add_post("/memory/recall", _memory_recall)
    app.router.add_post("/session/reset", _session_reset)
    app.router.add_post("/life/sync", _life_sync)
    app.router.add_get("/life/status", _life_status)
    app.router.add_get("/life/outbox", _life_outbox)
    app.router.add_post("/life/outbox/ack", _life_outbox_ack)
    app.router.add_get("/life/events", _life_events)
    app.router.add_get("/plot/state", _plot_state)
    app.router.add_post("/plot/choice", _plot_choice)
    app.router.add_post("/plot/direct", _plot_direct)
    app.router.add_get("/maintenance/status", _maintenance_status)
    app.router.add_post("/maintenance/run", _maintenance_run)
    app.router.add_get("/maintenance/backups", _maintenance_backups)
    app.router.add_post("/maintenance/backups/{name}/verify", _maintenance_backup_verify)
    if owns_runtime:
        app.on_startup.append(_start_maintenance)
        app.on_startup.append(_start_life_scheduler)
        app.on_cleanup.append(_close_runtime)
    return app


async def _health(request: web.Request) -> web.Response:
    config = request.app[CONFIG_KEY]
    roles = request.app[ROLES_KEY]
    provider_status = (
        request.app[PROVIDER_SETTINGS_KEY].status()
        if PROVIDER_SETTINGS_KEY in request.app
        else {
            "base_url": config.provider_base_url,
            "model": config.provider_model,
            "api_key_configured": bool(config.provider_api_key),
        }
    )
    return _ok(
        {
            "protocol_version": PROTOCOL_VERSION,
            "backend": "spring_haven_core",
            "host": config.host,
            "port": config.port,
            "roles": roles.ids(),
            "provider_configured": bool(
                provider_status.get("base_url") and provider_status.get("model")
            ),
            "provider": provider_status,
            "provider_runtime": request.app[SERVICE_KEY].provider_runtime_status(),
            "memory_backend": "heartloom",
            "memory_organizer_enabled": config.memory_organizer_enabled,
            "memory": request.app[SERVICE_KEY].memory_status(),
            "rag": (
                request.app[SERVICE_KEY].rag_status()
                if request.app[SERVICE_KEY].rag is not None
                else {"backend": "unavailable"}
            ),
            "maintenance": request.app[SERVICE_KEY].storage_maintenance_status(),
            "life": request.app[SERVICE_KEY].life_status(),
        }
    )


async def _provider_status(request: web.Request) -> web.Response:
    if PROVIDER_SETTINGS_KEY not in request.app:
        return _error(503, "runtime provider settings are unavailable", retryable=False)
    status = request.app[PROVIDER_SETTINGS_KEY].status()
    status["runtime"] = request.app[SERVICE_KEY].provider_runtime_status()
    return _ok(status)


async def _provider_config(request: web.Request) -> web.Response:
    if PROVIDER_SETTINGS_KEY not in request.app:
        return _error(503, "runtime provider settings are unavailable", retryable=False)
    try:
        payload: Any = await request.json()
        if not isinstance(payload, dict):
            raise ProviderConfigurationError("request body must be a JSON object")
        persist = payload.get("persist", True)
        clear_api_key = payload.get("clear_api_key", False)
        allow_insecure_http = payload.get("allow_insecure_http", False)
        if not all(
            isinstance(value, bool)
            for value in (persist, clear_api_key, allow_insecure_http)
        ):
            raise ProviderConfigurationError(
                "persist, clear_api_key and allow_insecure_http must be boolean"
            )
        status = request.app[PROVIDER_SETTINGS_KEY].update(
            base_url=payload.get("base_url", ""),
            model=payload.get("model", ""),
            api_key=payload.get("api_key"),
            clear_api_key=clear_api_key,
            persist=persist,
            allow_insecure_http=allow_insecure_http,
        )
        return _ok(status)
    except (ProviderConfigurationError, ValueError) as exc:
        return _error(400, str(exc), retryable=False)


async def _provider_profile_config(request: web.Request) -> web.Response:
    if PROVIDER_SETTINGS_KEY not in request.app:
        return _error(503, "runtime provider settings are unavailable", retryable=False)
    try:
        payload: Any = await request.json()
        if not isinstance(payload, dict):
            raise ProviderConfigurationError("request body must be a JSON object")
        persist = payload.get("persist", True)
        clear_api_key = payload.get("clear_api_key", False)
        enabled = payload.get("enabled", True)
        inherit_chat_key = payload.get("inherit_chat_key", False)
        allow_insecure_http = payload.get("allow_insecure_http", None)
        if not all(
            isinstance(value, bool)
            for value in (persist, clear_api_key, enabled, inherit_chat_key)
        ) or (
            allow_insecure_http is not None
            and not isinstance(allow_insecure_http, bool)
        ):
            raise ProviderConfigurationError(
                "persist, clear_api_key, enabled, inherit_chat_key and allow_insecure_http must be boolean"
            )
        status = request.app[PROVIDER_SETTINGS_KEY].update_profile(
            str(payload.get("capability", "")),
            base_url=payload.get("base_url", ""),
            model=payload.get("model", ""),
            api_key=payload.get("api_key"),
            clear_api_key=clear_api_key,
            persist=persist,
            enabled=enabled,
            protocol=payload.get("protocol", ""),
            inherit_chat_key=inherit_chat_key,
            allow_insecure_http=allow_insecure_http,
            extra_headers=payload.get("extra_headers"),
        )
        return _ok(status)
    except (ProviderConfigurationError, ValueError) as exc:
        return _error(400, str(exc), retryable=False)


async def _home_recollection(request: web.Request) -> web.Response:
    try:
        allowed = home_exchange.shared_recollection(request.app[SERVICE_KEY].memory, await request.json())
    except (ValueError, MemoryStoreError):
        return _error(400, "invalid household recollection", retryable=False)
    return _ok({"allowed": allowed})


async def _home_memories(request: web.Request) -> web.Response:
    try:
        count = home_exchange.remember(request.app[SERVICE_KEY].memory, await request.json())
    except (ValueError, MemoryStoreError):
        return _error(400, "invalid household memories", retryable=False)
    return _ok({"written": count})


async def _home_dialogue(request: web.Request) -> web.Response:
    try:
        body = await request.json()
    except ValueError:
        body = None
    if isinstance(body, dict) and body.get("event") == "associate":
        if not home_association.valid(body):
            return _error(400, "invalid household association", retryable=False)
        return _ok(await home_association.choose(request.app[SERVICE_KEY], request.app[ROLES_KEY], body))
    if home_exchange.valid_scene(body):
        return _ok(await home_exchange.exchange(request.app[SERVICE_KEY], request.app[ROLES_KEY], body))
    # Older clients send just two labels and expect the original two-line format.
    if not isinstance(body, dict) or set(body) != {"event", "period"}:
        return _error(400, "expected event and period", retryable=False)
    event, period = body["event"], body["period"]
    if (not isinstance(event, str) or event not in home_lines.ACTIVITIES
            or not isinstance(period, str) or period not in home_lines.PERIODS):
        return _error(400, "unknown activity or time of day", retryable=False)
    context = home_lines.PERIODS[period] + "。" + home_lines.ACTIVITIES[event]
    provider = request.app[SERVICE_KEY].provider
    try:
        reply = await asyncio.wait_for(
            provider.complete(home_lines.PROMPT, [{"role": "user", "content": context}]),
            timeout=7,
        )
    except (ProviderError, TimeoutError, OSError):
        return _ok({"lines": []})
    return _ok({"lines": home_lines.lines(reply.text) if isinstance(reply.text, str) else []})


async def _provider_diagnose(request: web.Request) -> web.Response:
    provider = request.app[SERVICE_KEY].provider
    if not isinstance(provider, OpenAICompatibleProvider):
        return _error(503, "runtime provider diagnostics are unavailable", retryable=False)
    try:
        payload: Any = await request.json()
        if not isinstance(payload, dict):
            raise ProviderConfigurationError("request body must be a JSON object")
        draft_raw = payload.get("draft")
        draft = draft_raw if isinstance(draft_raw, dict) else None
        return _ok(await provider.diagnose(str(payload.get("capability", "")), draft))
    except ProviderConfigurationError as exc:
        return _error(400, str(exc), retryable=False)
    except ProviderError as exc:
        LOGGER.warning("provider diagnostic failure: %s", exc)
        return _error(502, str(exc), retryable=True)


async def _provider_fallback_config(request: web.Request) -> web.Response:
    if PROVIDER_SETTINGS_KEY not in request.app:
        return _error(503, "runtime provider settings are unavailable", retryable=False)
    try:
        payload: Any = await request.json()
        if not isinstance(payload, dict):
            raise ProviderConfigurationError("request body must be a JSON object")
        candidates = request.app[PROVIDER_SETTINGS_KEY].update_fallbacks(
            str(payload.get("capability", "")), payload.get("candidates", [])
        )
        return _ok(
            {
                "capability": str(payload.get("capability", "")),
                "candidates": candidates,
            }
        )
    except (ProviderConfigurationError, ValueError) as exc:
        return _error(400, str(exc), retryable=False)


async def _network_proxy_status(request: web.Request) -> web.Response:
    if PROVIDER_SETTINGS_KEY not in request.app:
        return _error(503, "runtime provider settings are unavailable", retryable=False)
    return _ok({"network_proxy": request.app[PROVIDER_SETTINGS_KEY].proxy_config()})


async def _network_proxy_config(request: web.Request) -> web.Response:
    if PROVIDER_SETTINGS_KEY not in request.app:
        return _error(503, "runtime provider settings are unavailable", retryable=False)
    try:
        payload: Any = await request.json()
        network_proxy = request.app[PROVIDER_SETTINGS_KEY].update_network_proxy(
            payload
        )
        return _ok({"network_proxy": network_proxy})
    except (ProviderConfigurationError, ValueError) as exc:
        return _error(400, str(exc), retryable=False)


async def _vision_analyze(request: web.Request) -> web.Response:
    provider = request.app[SERVICE_KEY].provider
    if not isinstance(provider, OpenAICompatibleProvider):
        return _error(503, "vision runtime is unavailable", retryable=False)
    try:
        payload: Any = await request.json()
        if not isinstance(payload, dict):
            raise RequestValidationError("request body must be a JSON object")
        image_base64 = str(payload.get("image_base64", "")).strip()
        mime_type = str(payload.get("mime_type", "")).strip().lower()
        if mime_type not in {"image/jpeg", "image/png", "image/webp"}:
            raise RequestValidationError("unsupported image MIME type")
        try:
            image_bytes = base64.b64decode(image_base64, validate=True)
        except (binascii.Error, ValueError) as exc:
            raise RequestValidationError("image_base64 is invalid") from exc
        if not 1 <= len(image_bytes) <= 6_000_000:
            raise RequestValidationError("image must contain 1-6000000 bytes")
        symbolic_context = payload.get("symbolic_context", {})
        if not isinstance(symbolic_context, dict):
            raise RequestValidationError("symbolic_context must be a JSON object")
        if len(json.dumps(symbolic_context, ensure_ascii=False)) > 32_000:
            raise RequestValidationError("symbolic_context is too large")
        reply = await provider.describe_image(
            image_base64=image_base64,
            mime_type=mime_type,
            question=str(payload.get("question", "")),
            symbolic_context=symbolic_context,
        )
        if reply.finish_reason == "length":
            raise ProviderError("vision provider output exceeded its token limit")
        return _ok(
            {
                "text": reply.text,
                "structured": reply.structured,
                "finish_reason": reply.finish_reason,
                "provider": "companion_core",
            }
        )
    except RequestValidationError as exc:
        return _error(400, str(exc), retryable=False)
    except ProviderError as exc:
        LOGGER.warning("vision provider failure: %s", exc)
        return _error(502, str(exc), retryable=True)


async def _audio_transcribe(request: web.Request) -> web.Response:
    provider = request.app[SERVICE_KEY].provider
    if not isinstance(provider, OpenAICompatibleProvider):
        return _error(503, "speech recognition runtime is unavailable", retryable=False)
    try:
        mime_type = request.headers.get("Content-Type", "").split(";", 1)[0].strip().lower()
        if mime_type not in {"audio/wav", "audio/x-wav", "application/octet-stream"}:
            raise RequestValidationError("audio body must use WAV content type")
        audio_bytes = await request.read()
        if not 44 <= len(audio_bytes) <= 8_000_000:
            raise RequestValidationError("audio body must contain 44-8000000 bytes")
        if audio_bytes[:4] != b"RIFF" or audio_bytes[8:12] != b"WAVE":
            raise RequestValidationError("audio body must be a PCM WAV file")
        reply = await provider.transcribe_audio(
            audio_bytes,
            filename="spring-haven-voice-input.wav",
            mime_type="audio/wav",
            language=request.query.get("language", "zh"),
        )
        return _ok(
            {
                "text": reply.text,
                "language": reply.language,
                "provider": "companion_core",
            }
        )
    except RequestValidationError as exc:
        return _error(400, str(exc), retryable=False)
    except ProviderError as exc:
        LOGGER.warning("speech recognition provider failure: %s", exc)
        return _error(502, str(exc), retryable=exc.failover_allowed)


async def _audio_speech(request: web.Request) -> web.Response:
    provider = request.app[SERVICE_KEY].provider
    if not isinstance(provider, OpenAICompatibleProvider):
        return _error(503, "speech synthesis runtime is unavailable", retryable=False)
    try:
        payload: Any = await request.json()
        if not isinstance(payload, dict):
            raise RequestValidationError("request body must be a JSON object")
        text = str(payload.get("input", payload.get("text", ""))).replace("\x00", " ").strip()
        if not text:
            raise RequestValidationError("speech input text is empty")
        if len(text) > 4_000:
            raise RequestValidationError("speech input text exceeded 4000 characters")
        response_format = str(payload.get("response_format", "wav")).strip().lower()
        speed = payload.get("speed", 1.0)
        voice = str(payload.get("voice", "")).strip()
        reply = await provider.synthesize_speech(
            text,
            voice=voice,
            response_format=response_format,
            speed=speed,
        )
        return _ok(
            {
                "audio_base64": base64.b64encode(reply.audio).decode("ascii"),
                "mime_type": reply.mime_type,
                "provider": "companion_core",
            }
        )
    except RequestValidationError as exc:
        return _error(400, str(exc), retryable=False)
    except ProviderError as exc:
        LOGGER.warning("speech synthesis provider failure: %s", exc)
        return _error(502, str(exc), retryable=exc.failover_allowed)


async def _rag_status(request: web.Request) -> web.Response:
    try:
        return _ok(request.app[SERVICE_KEY].rag_status())
    except (RequestValidationError, RagStoreError, ValueError) as exc:
        return _error(503, str(exc), retryable=False)


async def _rag_config(request: web.Request) -> web.Response:
    if PROVIDER_SETTINGS_KEY not in request.app:
        return _error(503, "runtime provider settings are unavailable", retryable=False)
    try:
        payload: Any = await request.json()
        settings = request.app[PROVIDER_SETTINGS_KEY].update_rag(payload)
        return _ok({"settings": settings, "status": request.app[SERVICE_KEY].rag_status()})
    except (ProviderConfigurationError, RequestValidationError, ValueError) as exc:
        return _error(400, str(exc), retryable=False)


async def _rag_documents(request: web.Request) -> web.Response:
    try:
        entries = request.app[SERVICE_KEY].list_rag_documents(
            request.query.get("limit", 100)
        )
        return _ok({"documents": entries, "count": len(entries)})
    except (RequestValidationError, RagStoreError, ValueError) as exc:
        return _error(400, str(exc), retryable=False)


async def _rag_put_document(request: web.Request) -> web.Response:
    try:
        payload: Any = await request.json()
        document = await request.app[SERVICE_KEY].put_rag_document(payload)
        return _ok({"document": document})
    except (RequestValidationError, RagStoreError, ValueError) as exc:
        return _error(400, str(exc), retryable=False)


async def _rag_batch_documents(request: web.Request) -> web.Response:
    try:
        payload: Any = await request.json()
        result = await request.app[SERVICE_KEY].batch_rag_documents(payload)
        return _ok(result)
    except (RequestValidationError, RagStoreError, ValueError) as exc:
        return _error(400, str(exc), retryable=False)


async def _rag_get_document(request: web.Request) -> web.Response:
    try:
        document = request.app[SERVICE_KEY].get_rag_document(
            request.match_info["document_id"]
        )
        return _ok({"document": document})
    except (RequestValidationError, RagStoreError, ValueError) as exc:
        return _error(404, str(exc), retryable=False)


async def _rag_import_document(request: web.Request) -> web.Response:
    try:
        payload: Any = await request.json()
        if not isinstance(payload, dict):
            raise RequestValidationError("request body must be a JSON object")
        encoded = str(payload.get("content_base64", "")).strip()
        try:
            content = base64.b64decode(encoded, validate=True)
        except (binascii.Error, ValueError) as exc:
            raise RequestValidationError("content_base64 is invalid") from exc
        extracted = extract_document(str(payload.get("filename", "")), content)
        metadata = payload.get("metadata", {})
        if not isinstance(metadata, dict):
            raise RequestValidationError("metadata must be a JSON object")
        metadata = {
            **metadata,
            "import_filename": extracted["filename"],
            "import_extension": extracted["extension"],
        }
        document_payload = {
            "document_id": payload.get("document_id", ""),
            "title": str(payload.get("title", "")).strip() or extracted["title"],
            "text": extracted["text"],
            "scope": payload.get("scope", "*"),
            "source_uri": payload.get("source_uri", ""),
            "metadata": metadata,
        }
        document = await request.app[SERVICE_KEY].put_rag_document(document_payload)
        return _ok({"document": document, "import": extracted})
    except (RequestValidationError, RagStoreError, DocumentImportError, ValueError) as exc:
        return _error(400, str(exc), retryable=False)


async def _rag_import_url(request: web.Request) -> web.Response:
    try:
        payload: Any = await request.json()
        if not isinstance(payload, dict):
            raise RequestValidationError("request body must be a JSON object")
        url = _validated_import_url(payload.get("url", ""))
        _reject_private_import_host(
            url,
            bool(getattr(request.app[CONFIG_KEY], "rag_import_allow_private", False)),
        )
        timeout = ClientTimeout(total=20)
        proxy_settings = (
            request.app[PROVIDER_SETTINGS_KEY].proxy_config()
            if PROVIDER_SETTINGS_KEY in request.app
            else {"mode": "direct", "url": ""}
        )
        proxy_mode = str(proxy_settings.get("mode", "direct"))
        proxy_url = (
            str(proxy_settings.get("url", ""))
            if proxy_mode == "custom"
            else None
        )
        async with ClientSession(
            timeout=timeout,
            trust_env=proxy_mode == "system",
        ) as session:
            async with session.get(
                url,
                allow_redirects=False,
                headers={"User-Agent": "Spring-Haven-Core/0.1 knowledge-import"},
                proxy=proxy_url,
            ) as response:
                if response.status < 200 or response.status >= 300:
                    raise RequestValidationError(
                        f"web import returned HTTP {response.status}"
                    )
                content = await response.content.read(20_000_001)
                if len(content) > 20_000_000:
                    raise RequestValidationError("web document is too large")
                extracted = extract_web_document(
                    url, response.headers.get("Content-Type", "text/plain"), content
                )
        metadata = payload.get("metadata", {})
        if not isinstance(metadata, dict):
            raise RequestValidationError("metadata must be a JSON object")
        document = await request.app[SERVICE_KEY].put_rag_document(
            {
                "document_id": payload.get("document_id", ""),
                "title": str(payload.get("title", "")).strip() or extracted["title"],
                "text": extracted["text"],
                "scope": payload.get("scope", "*"),
                "source_uri": url,
                "metadata": {**metadata, "import_type": "web"},
            }
        )
        return _ok({"document": document, "import": extracted})
    except (RequestValidationError, RagStoreError, DocumentImportError, ValueError) as exc:
        return _error(400, str(exc), retryable=False)
    except Exception as exc:
        LOGGER.warning("web knowledge import failed: %s", type(exc).__name__)
        return _error(502, "web document could not be downloaded", retryable=True)


async def _rag_delete_document(request: web.Request) -> web.Response:
    try:
        deleted = request.app[SERVICE_KEY].delete_rag_document(
            request.match_info["document_id"]
        )
        return _ok({"deleted": deleted})
    except (RequestValidationError, RagStoreError, ValueError) as exc:
        return _error(400, str(exc), retryable=False)


async def _rag_search(request: web.Request) -> web.Response:
    try:
        payload: Any = await request.json()
        entries = await request.app[SERVICE_KEY].search_rag(payload)
        return _ok({"entries": entries, "count": len(entries)})
    except (RequestValidationError, RoleConfigurationError, RagStoreError, ValueError) as exc:
        return _error(400, str(exc), retryable=False)


async def _rag_reindex(request: web.Request) -> web.Response:
    try:
        return _ok(await request.app[SERVICE_KEY].reindex_rag())
    except (RequestValidationError, RagStoreError, ValueError) as exc:
        return _error(400, str(exc), retryable=False)


async def _chat(request: web.Request) -> web.Response:
    service = request.app[SERVICE_KEY]
    try:
        payload: Any = await request.json()
        return _ok(await service.chat(payload))
    except (RequestValidationError, RoleConfigurationError, ValueError) as exc:
        return _error(400, str(exc), retryable=False)
    except ProviderError as exc:
        LOGGER.warning("provider failure: %s", exc)
        return _error(502, str(exc), retryable=True)
    except Exception:
        LOGGER.exception("unexpected chat failure")
        return _error(500, "companion core failed", retryable=True)


async def _orchestrate(request: web.Request) -> web.Response:
    orchestrator = request.app[ORCHESTRATOR_KEY]
    try:
        payload: Any = await request.json()
        return _ok(await orchestrator.orchestrate(payload))
    except (RequestValidationError, RoleConfigurationError, MemoryStoreError, ValueError) as exc:
        return _error(400, str(exc), retryable=False)
    except ProviderError as exc:
        LOGGER.warning("provider failure during orchestration: %s", exc)
        return _error(502, str(exc), retryable=True)
    except Exception:
        LOGGER.exception("unexpected orchestration failure")
        return _error(500, "companion orchestration failed", retryable=True)


async def _memory_status(request: web.Request) -> web.Response:
    service = request.app[SERVICE_KEY]
    try:
        return _ok(
            service.memory_status(
                request.query.get("save_id", ""),
                request.query.get("role_id", ""),
            )
        )
    except (RequestValidationError, RoleConfigurationError, MemoryStoreError, ValueError) as exc:
        return _error(400, str(exc), retryable=False)


async def _maintenance_status(request: web.Request) -> web.Response:
    return _ok(request.app[SERVICE_KEY].storage_maintenance_status())


async def _maintenance_run(request: web.Request) -> web.Response:
    try:
        payload: Any = await request.json()
        if not isinstance(payload, dict):
            raise RequestValidationError("request body must be a JSON object")
        force_backup = payload.get("force_backup", False)
        if not isinstance(force_backup, bool):
            raise RequestValidationError("force_backup must be boolean")
        result = await asyncio.to_thread(
            request.app[SERVICE_KEY].run_storage_maintenance,
            force_backup=force_backup,
        )
        return _ok(result)
    except (RequestValidationError, ValueError) as exc:
        return _error(400, str(exc), retryable=False)


async def _maintenance_backups(request: web.Request) -> web.Response:
    backups = request.app[SERVICE_KEY].list_storage_backups()
    return _ok({"backups": backups, "count": len(backups)})


async def _maintenance_backup_verify(request: web.Request) -> web.Response:
    try:
        return _ok(
            request.app[SERVICE_KEY].verify_storage_backup(request.match_info["name"])
        )
    except (OSError, ValueError, json.JSONDecodeError) as exc:
        return _error(400, str(exc), retryable=False)


async def _memory_entries(request: web.Request) -> web.Response:
    service = request.app[SERVICE_KEY]
    try:
        entries = service.list_memories(
            request.query.get("save_id"),
            request.query.get("role_id", ""),
            request.query.get("query", ""),
            request.query.get("limit", 100),
        )
        return _ok({"entries": entries, "count": len(entries), "backend": "heartloom"})
    except (RequestValidationError, RoleConfigurationError, MemoryStoreError, ValueError) as exc:
        return _error(400, str(exc), retryable=False)


async def _memory_graph(request: web.Request) -> web.Response:
    service = request.app[SERVICE_KEY]
    try:
        # 记忆图是 O(n²) 的重操作，放到 worker 线程避免阻塞事件循环。
        graph = await asyncio.to_thread(
            service.memory_graph,
            request.query.get("save_id"),
            request.query.get("scope", ""),
            request.query.get("query", ""),
            request.query.get("limit", 120),
        )
        return _ok(graph)
    except (RequestValidationError, RoleConfigurationError, MemoryStoreError, ValueError) as exc:
        return _error(400, str(exc), retryable=False)


async def _memory_put(request: web.Request) -> web.Response:
    service = request.app[SERVICE_KEY]
    try:
        payload: Any = await request.json()
        return _ok({"entry": service.put_memory(payload), "backend": "heartloom"})
    except (RequestValidationError, RoleConfigurationError, MemoryStoreError, ValueError) as exc:
        return _error(400, str(exc), retryable=False)


async def _heartloom_graph(request: web.Request) -> web.Response:
    service = request.app[SERVICE_KEY]
    try:
        data = service.graph_data(dict(request.query))
        return _ok({"graph_version": 2, **data})
    except (RequestValidationError, RoleConfigurationError, MemoryStoreError, ValueError) as exc:
        return _error(400, str(exc), retryable=False)


async def _memory_recall(request: web.Request) -> web.Response:
    service = request.app[SERVICE_KEY]
    try:
        payload: Any = await request.json()
        entries = await asyncio.to_thread(service.recall_memories, payload)
        return _ok({"entries": entries, "count": len(entries), "backend": "heartloom"})
    except (RequestValidationError, RoleConfigurationError, MemoryStoreError, ValueError) as exc:
        return _error(400, str(exc), retryable=False)


async def _memory_delete(request: web.Request) -> web.Response:
    service = request.app[SERVICE_KEY]
    try:
        deleted = service.delete_memory(
            request.query.get("save_id"), request.match_info["memory_id"]
        )
        return _ok({"deleted": deleted, "backend": "heartloom"})
    except (RequestValidationError, RoleConfigurationError, MemoryStoreError, ValueError) as exc:
        return _error(400, str(exc), retryable=False)


async def _session_reset(request: web.Request) -> web.Response:
    service = request.app[SERVICE_KEY]
    try:
        payload = await request.json()
        if not isinstance(payload, dict):
            raise RequestValidationError("request body must be a JSON object")
        return _ok(service.reset_session(payload.get("save_id")))
    except (RequestValidationError, ValueError) as exc:
        return _error(400, str(exc), retryable=False)


async def _life_sync(request: web.Request) -> web.Response:
    try:
        payload: Any = await request.json()
        data = await asyncio.to_thread(
            request.app[SERVICE_KEY].sync_life_state, payload
        )
        service = request.app[SERVICE_KEY]
        weather_service = getattr(service, "weather", None)
        if weather_service is not None:
            data["weather"] = await weather_service.current()
        return _ok(data)
    except (RequestValidationError, MemoryStoreError, ValueError) as exc:
        return _error(400, str(exc), retryable=False)


async def _life_status(request: web.Request) -> web.Response:
    try:
        return _ok(
            request.app[SERVICE_KEY].life_status(request.query.get("save_id", ""))
        )
    except (RequestValidationError, MemoryStoreError, ValueError) as exc:
        return _error(400, str(exc), retryable=False)


async def _life_outbox(request: web.Request) -> web.Response:
    try:
        deliveries = request.app[SERVICE_KEY].poll_life_outbox(
            request.query.get("save_id"), request.query.get("limit", 16)
        )
        return _ok({"deliveries": deliveries, "count": len(deliveries)})
    except (RequestValidationError, MemoryStoreError, ValueError) as exc:
        return _error(400, str(exc), retryable=False)


async def _life_outbox_ack(request: web.Request) -> web.Response:
    try:
        payload: Any = await request.json()
        return _ok(request.app[SERVICE_KEY].ack_life_outbox(payload))
    except (RequestValidationError, MemoryStoreError, ValueError) as exc:
        return _error(400, str(exc), retryable=False)


async def _life_events(request: web.Request) -> web.Response:
    try:
        events = request.app[SERVICE_KEY].list_life_events(
            request.query.get("save_id"),
            request.query.get("role_id", ""),
            request.query.get("action", ""),
            request.query.get("limit", 200),
            request.query.get("before_unix", 0),
        )
        return _ok({"events": events, "count": len(events)})
    except (RequestValidationError, MemoryStoreError, ValueError) as exc:
        return _error(400, str(exc), retryable=False)


async def _plot_state(request: web.Request) -> web.Response:
    """"她的心事"(ADR-016):dashboard 露出与节拍时间线的数据源。"""
    try:
        return _ok(
            request.app[SERVICE_KEY].plot_status(request.query.get("save_id", ""))
        )
    except (RequestValidationError, MemoryStoreError, ValueError) as exc:
        return _error(400, str(exc), retryable=False)


async def _plot_choice(request: web.Request) -> web.Response:
    """枢轴节拍的玩家选择;空转(无枢轴激活)按 400 报错,不静默。"""
    try:
        payload: Any = await request.json()
        data = await asyncio.to_thread(request.app[SERVICE_KEY].apply_plot_choice, payload)
        return _ok(data)
    except (RequestValidationError, BeatConfigurationError, ValueError) as exc:
        return _error(400, str(exc), retryable=False)
    except MemoryStoreError as exc:
        return _error(500, str(exc), retryable=True)


async def _plot_direct(request: web.Request) -> web.Response:
    """ADR-016 修订1:导演注入。observation 必填,缺失一律 400——
    导演只能通过她能感知到的东西改变世界。"""
    try:
        payload: Any = await request.json()
        data = await asyncio.to_thread(request.app[SERVICE_KEY].direct_plot, payload)
        return _ok(data)
    except (RequestValidationError, BeatConfigurationError, ValueError) as exc:
        return _error(400, str(exc), retryable=False)
    except MemoryStoreError as exc:
        return _error(500, str(exc), retryable=True)


def _validated_import_url(value: Any) -> str:
    normalized = str(value).strip()
    if not normalized or len(normalized) > 2_048:
        raise RequestValidationError("web import URL is invalid")
    parsed = urlparse(normalized)
    if parsed.scheme not in {"http", "https"} or not parsed.hostname:
        raise RequestValidationError("web import URL must use http or https")
    if parsed.username or parsed.password:
        raise RequestValidationError("web import URL cannot contain credentials")
    if parsed.scheme == "http" and parsed.hostname not in {
        "127.0.0.1",
        "localhost",
        "::1",
    }:
        raise RequestValidationError("remote web imports must use HTTPS")
    return normalized


def _reject_private_import_host(url: str, allow_private: bool) -> None:
    """解析主机名并拒绝私网/环回地址，防止 web 导入触碰内网服务或云元数据。"""
    if allow_private:
        return
    hostname = urlparse(url).hostname or ""
    try:
        infos = socket.getaddrinfo(hostname, None)
    except socket.gaierror as exc:
        raise RequestValidationError(
            f"web import host could not be resolved: {hostname}"
        ) from exc
    for info in infos:
        ip = ipaddress.ip_address(info[4][0])
        if not ip.is_global:
            raise RequestValidationError(
                "web import host resolves to a private address; set "
                "rag_import_allow_private in core_config.json to allow it"
            )


def _ok(data: dict[str, Any]) -> web.Response:
    return web.json_response({"status": "ok", "data": data})


def _error(status: int, message: str, retryable: bool) -> web.Response:
    return web.json_response(
        {"status": "error", "message": message, "retryable": retryable},
        status=status,
    )


async def _close_runtime(app: web.Application) -> None:
    tasks = [app.get(MAINTENANCE_TASK_KEY), app.get(LIFE_TASK_KEY)]
    active_tasks = [task for task in tasks if isinstance(task, asyncio.Task)]
    for task in active_tasks:
        task.cancel()
    if active_tasks:
        await asyncio.gather(*active_tasks, return_exceptions=True)
    await app[SERVICE_KEY].aclose()


async def _start_maintenance(app: web.Application) -> None:
    app[MAINTENANCE_TASK_KEY] = asyncio.create_task(_maintenance_loop(app))


async def _start_life_scheduler(app: web.Application) -> None:
    app[LIFE_TASK_KEY] = asyncio.create_task(_life_scheduler_loop(app))


async def _maintenance_loop(app: web.Application) -> None:
    await asyncio.sleep(2.0)
    while True:
        try:
            result = await asyncio.to_thread(
                app[SERVICE_KEY].run_storage_maintenance, force_backup=False
            )
            if result.get("state") == "error":
                LOGGER.error("storage maintenance failed: %s", result.get("error", ""))
        except asyncio.CancelledError:
            raise
        except Exception:
            LOGGER.exception("unexpected storage maintenance failure")
        await asyncio.sleep(6 * 60 * 60)


async def _life_scheduler_loop(app: web.Application) -> None:
    await asyncio.sleep(5.0)
    digest_ticks = 0
    while True:
        try:
            result = await app[SERVICE_KEY].run_due_life_events()
            if int(result.get("failed", 0)) > 0:
                LOGGER.warning("offline life scheduler failures: %s", result)
        except asyncio.CancelledError:
            raise
        except Exception:
            LOGGER.exception("unexpected offline life scheduler failure")
        try:
            decay_result = await asyncio.to_thread(
                app[SERVICE_KEY].advance_life_state_decay_all
            )
            if decay_result:
                LOGGER.info("life decay advanced: %s", decay_result)
        except asyncio.CancelledError:
            raise
        except Exception:
            LOGGER.exception("unexpected life decay failure")
        try:
            # ADR-016:节拍求值(纯规则,零 LLM)——世界时由时钟派生,60s tick 即世界时 tick
            beats_result = await app[SERVICE_KEY].run_due_beats()
            if int(beats_result.get("advanced", 0)) > 0:
                LOGGER.info("story beats advanced: %s", beats_result)
        except asyncio.CancelledError:
            raise
        except Exception:
            LOGGER.exception("unexpected story beat scheduler failure")
        digest_ticks += 1
        if digest_ticks >= 15:  # every ~15 minutes
            digest_ticks = 0
            try:
                digest_result = await app[SERVICE_KEY].run_due_life_digests()
                if int(digest_result.get("failed", 0)) > 0:
                    LOGGER.warning("life digest scheduler failures: %s", digest_result)
            except asyncio.CancelledError:
                raise
            except Exception:
                LOGGER.exception("unexpected life digest scheduler failure")
            try:
                weekly_result = await app[SERVICE_KEY].run_due_weekly_insights()
                if int(weekly_result.get("failed", 0)) > 0:
                    LOGGER.warning("weekly insight scheduler failures: %s", weekly_result)
            except asyncio.CancelledError:
                raise
            except Exception:
                LOGGER.exception("unexpected weekly insight scheduler failure")
            try:
                # ADR-013:夜织(世界日关闭后的巩固蒸馏)
                nightly_result = await app[SERVICE_KEY].run_due_nightly_consolidation()
                if int(nightly_result.get("woven", 0)) > 0:
                    LOGGER.info("nightly weave woven: %s", nightly_result)
                if int(nightly_result.get("failed", 0)) > 0:
                    LOGGER.warning("nightly weave failures: %s", nightly_result)
            except asyncio.CancelledError:
                raise
            except Exception:
                LOGGER.exception("unexpected nightly weave scheduler failure")
            try:
                # ADR-013:季织(每 90 世界日的「这一季的我」)
                season_result = await app[SERVICE_KEY].run_due_season_weave()
                if int(season_result.get("woven", 0)) > 0:
                    LOGGER.info("season weave woven: %s", season_result)
                if int(season_result.get("failed", 0)) > 0:
                    LOGGER.warning("season weave failures: %s", season_result)
            except asyncio.CancelledError:
                raise
            except Exception:
                LOGGER.exception("unexpected season weave scheduler failure")
            try:
                milestone_result = await app[SERVICE_KEY].run_due_milestones()
                if int(milestone_result.get("unlocked", 0)) > 0:
                    LOGGER.info("milestones unlocked: %s", milestone_result)
            except asyncio.CancelledError:
                raise
            except Exception:
                LOGGER.exception("unexpected milestone scheduler failure")
            try:
                # ADR-001 Phase 3:三态生命周期 + embedding 限速回填
                lifecycle_result = await asyncio.to_thread(
                    app[SERVICE_KEY].apply_memory_lifecycle
                )
                if int(lifecycle_result.get("dormant", 0)) + int(
                    lifecycle_result.get("archived", 0)
                ) > 0:
                    LOGGER.info("memory lifecycle transitions: %s", lifecycle_result)
                backfilled = await app[SERVICE_KEY].backfill_memory_embeddings()
                if backfilled:
                    LOGGER.info("memory embeddings backfilled: %s", backfilled)
                linked = await asyncio.to_thread(
                    lambda: app[SERVICE_KEY].backfill_memory_links(
                        save_id=None, limit=40
                    )
                )
                if linked:
                    LOGGER.info("memory links backfilled: %s", linked)
            except asyncio.CancelledError:
                raise
            except Exception:
                LOGGER.exception("unexpected memory network scheduler failure")
        await asyncio.sleep(60.0)
