"""AI recommendation service backed by LangChain + Mimo (OpenAI-compatible API).

Loads the site corpus from the app's sites_seed.json (site_id = seed index + 1,
matching the app-side RDB auto-increment ids), builds a prompt from the user's
liked sites, and asks the model for strict-JSON recommendations with reasons.

Any failure (missing key, network error, malformed output) raises
RecommendUnavailable so the router can degrade to HTTP 503, letting the app
fall back to its local recommendation algorithm.
"""

import json
import logging
from pathlib import Path

logger = logging.getLogger('hhjy.recommend')

MAX_CORPUS_CHARS = 12000
KNOWLEDGE_FETCH_TIMEOUT = 10


class RecommendUnavailable(Exception):
    pass


def load_site_corpus(knowledge_base_url: str, cache_path: Path, local_path: Path) -> 'SiteCorpus':
    """加载遗址语料（RAG 知识库）：云端 OSS 优先 -> 本地缓存 -> 随包种子 三级回退。

    云端拉取成功后写缓存，之后即使 OSS 不可达，其他设备/下次启动仍可用
    最近一次的云端知识库。
    """
    if knowledge_base_url:
        try:
            import urllib.request
            req = urllib.request.Request(knowledge_base_url,
                                         headers={'User-Agent': 'hhjy-server/1.0'})
            with urllib.request.urlopen(req, timeout=KNOWLEDGE_FETCH_TIMEOUT) as resp:
                raw = json.loads(resp.read().decode('utf-8'))
            if isinstance(raw, list) and raw:
                cache_path.parent.mkdir(parents=True, exist_ok=True)
                cache_path.write_text(json.dumps(raw, ensure_ascii=False),
                                      encoding='utf-8')
                logger.info('knowledge base loaded from cloud: %s (%d sites)',
                            knowledge_base_url, len(raw))
                return SiteCorpus(raw)
            logger.warning('cloud knowledge base is not a non-empty list: %s',
                           knowledge_base_url)
        except Exception as exc:
            logger.warning('cloud knowledge base unavailable (%s), trying cache',
                           exc)
        if cache_path.is_file():
            try:
                raw = json.loads(cache_path.read_text(encoding='utf-8'))
                if isinstance(raw, list) and raw:
                    logger.info('knowledge base loaded from local cache: %s (%d sites)',
                                cache_path, len(raw))
                    return SiteCorpus(raw)
                logger.warning('knowledge cache is not a non-empty list: %s',
                               cache_path)
            except (OSError, ValueError) as exc:
                logger.warning('knowledge cache unreadable: %s', exc)
    return SiteCorpus(local_path)


class SiteCorpus:
    def __init__(self, seed):
        """seed: 随包种子路径（Path/str）或云端拉取的遗址记录列表。"""
        if isinstance(seed, (str, Path)):
            try:
                raw = json.loads(Path(seed).read_text(encoding='utf-8'))
            except (OSError, ValueError) as exc:
                raise RecommendUnavailable(f'cannot load sites seed: {exc}') from exc
        else:
            raw = seed
        if not isinstance(raw, list):
            raise RecommendUnavailable('sites seed is not a list')
        self.sites = []
        for idx, s in enumerate(raw, start=1):
            try:
                self.sites.append({
                    'site_id': idx,
                    'name': str(s.get('name', '')),
                    'era': str(s.get('era', '')),
                    'type': str(s.get('type', '')),
                    'city': str(s.get('city', '')),
                    'intro': str(s.get('intro', ''))[:160],
                    # RAG 全文资料（AI 问答检索用，不截断）
                    'intro_full': str(s.get('intro', '')),
                    'archaeology': str(s.get('archaeology', '')),
                    'events': str(s.get('events', '')),
                    'tourism': str(s.get('tourism', '')),
                })
            except (TypeError, AttributeError):
                continue
        self.by_id = {s['site_id']: s for s in self.sites}
        if not self.by_id:
            raise RecommendUnavailable('sites seed is empty or malformed')

    def describe(self, site_id: int) -> str:
        s = self.by_id.get(site_id)
        if not s:
            return ''
        return (f"[{s['site_id']}] {s['name']}｜{s['era']}｜{s['type']}｜{s['city']}：{s['intro']}")

    def corpus_digest(self) -> str:
        lines = [self.describe(i) for i in sorted(self.by_id)]
        text = '\n'.join(lines)
        return text[:MAX_CORPUS_CHARS]


PROMPT_TEMPLATE = """你是「黄河记忆」App 的遗址推荐专家。下面是全部 {total} 处黄河流域遗址的清单。

{corpus}

用户标记喜欢/收藏的遗址：
{liked}

请从清单中挑选 {top_n} 处与用户喜好最相关、但不在用户已喜欢列表里的遗址，
每处用一句不超过 60 字的中文说明推荐理由（结合年代、类型、地理与用户喜好的关联）。
只输出严格 JSON，不要任何其他文字，格式：
{{"items":[{{"site_id":1,"reason":"推荐理由"}},...]}}
"""


class RecommendService:
    def __init__(self, corpus: SiteCorpus, base_url: str, api_key: str, model: str):
        self.corpus = corpus
        self.base_url = base_url
        self.api_key = api_key
        self.model = model

    @property
    def available(self) -> bool:
        return bool(self.base_url and self.api_key and self.model)

    def _llm(self):
        from langchain_openai import ChatOpenAI
        return ChatOpenAI(
            base_url=self.base_url,
            api_key=self.api_key,
            model=self.model,
            temperature=0.4,
            timeout=30,
        )

    def recommend(self, liked_site_ids: list, top_n: int) -> list:
        if not self.available:
            raise RecommendUnavailable('Mimo API not configured')
        liked_ids = [i for i in liked_site_ids if i in self.corpus.by_id]
        if not liked_ids:
            liked_ids = list(self.corpus.by_id)[:1]
        liked = '\n'.join(self.corpus.describe(i) for i in liked_ids) or '（暂无）'
        prompt = PROMPT_TEMPLATE.format(
            total=len(self.corpus.by_id),
            corpus=self.corpus.corpus_digest(),
            liked=liked,
            top_n=top_n,
        )
        try:
            response = self._llm().invoke(prompt)
            content = response.content if isinstance(response.content, str) else str(response.content)
        except Exception as exc:  # network / SDK errors all degrade to 503
            logger.warning('Mimo invoke failed: %s', exc)
            raise RecommendUnavailable(f'llm invoke failed: {exc}') from exc
        items = self._parse_items(content, liked_ids, top_n)
        if not items:
            raise RecommendUnavailable('llm returned no valid items')
        return items

    def _parse_items(self, content: str, liked_ids: list, top_n: int) -> list:
        text = content.strip()
        if text.startswith('```'):
            text = text.strip('`')
            if text.startswith('json'):
                text = text[4:]
        try:
            data = json.loads(text)
        except ValueError:
            logger.warning('non-JSON llm output: %.200s', text)
            return []
        raw_items = data.get('items', []) if isinstance(data, dict) else []
        items = []
        seen = set()
        for raw in raw_items:
            if not isinstance(raw, dict):
                continue
            try:
                site_id = int(raw.get('site_id'))
            except (TypeError, ValueError):
                continue
            if site_id not in self.corpus.by_id or site_id in liked_ids or site_id in seen:
                continue
            seen.add(site_id)
            site = self.corpus.by_id[site_id]
            items.append({
                'site_id': site_id,
                'name': site['name'],
                'era': site['era'],
                'reason': str(raw.get('reason', ''))[:120],
            })
            if len(items) >= top_n:
                break
        return items
