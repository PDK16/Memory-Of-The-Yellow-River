"""AI 对话服务：基于 MiMo（OpenAI 兼容接口）+ RAG 的遗址问答助手。

每次问答先由 SiteKnowledgeBase（BM25）从 35 处遗址的全文资料中检索出
与问题最相关的若干份文档，作为唯一事实依据注入系统提示词，再结合用户
多轮对话历史由大模型生成回答。生成采用低温度，并要求模型"仅依据检索
资料作答、资料未提及须明说、事实信息与资料完全一致"，回答末尾追加
实际引用的遗址来源，确保遗址问题的回答与 App 收录事实相符。
"""

import json
import logging
import re

from rag_service import DEFAULT_TOP_K, SiteKnowledgeBase, build_evidence, cited_sites
from recommend_service import SiteCorpus

logger = logging.getLogger('hhjy.ai_chat')

MAX_HISTORY = 20
MAX_CONTENT_CHARS = 2000
MAX_REPLY_CHARS = 4000
MAX_QUERY_CHARS = 400
MAX_MODERATION_TITLE_CHARS = 100
MAX_MODERATION_CONTENT_CHARS = 5000

# 清理 MiMo 回复中的引用角标，如 "仰韶村遗址[1]"
CITATION_RE = re.compile(r'\[\d+\]')

MODERATION_PROMPT_TEMPLATE = """你是「黄河记忆」App 的攻略发布审核员。请审核用户准备发布的攻略是否合规、真实，规则如下：

1. 事实真实性：涉及 App 收录遗址的历史事实（遗址年代、朝代、文化类型、所在地点、重大事件等）必须准确。
   App 收录的遗址资料如下：
{corpus}
   示例：若用户写"仰韶村遗址属于商代文化"（实际为新石器时代仰韶文化）或年代朝代张冠李戴，视为不通过。
2. 内容合规性：不得包含危害国家利益、国家安全，损害国家统一与民族团结，宣扬暴力恐怖，
   色情低俗，辱骂攻击他人，以及违反法律法规的言论。
3. 其他：与遗址文化旅游完全无关的推销、诈骗引流信息，视为不通过。
4. 普通游记见闻、主观感受、行程安排等无法核实真伪的内容，默认通过，不要苛求。

待审核攻略：
标题：{title}
正文：{content}

只输出严格 JSON，不要任何其他文字，格式：
{{"pass": true, "reason": ""}}
或
{{"pass": false, "reason": "不通过的具体原因，不超过 80 字"}}
"""

SYSTEM_RAG_TEMPLATE = """你是「黄河记忆」App 的 AI 遗址讲解助手。以下是知识库检索出的、与用户问题最相关的遗址资料：

{evidence}

回答规则（必须严格遵守）：
1. 关于遗址的问题，只能依据上面的检索资料回答；资料中未提及的信息要明确说明"资料中未提及"，严禁编造、猜测或补充资料之外的"史实"。
2. 涉及遗址的年代、朝代、文化类型、所在地点、考古发现、重大事件等事实信息，必须与资料原文完全一致，不得改写或张冠李戴。
3. 用户若询问上面资料中没有的遗址，说明该遗址不在 App 收录范围（App 收录了黄河流域 35 处遗址），可据常识极简要地说明，并提醒以权威资料为准。
4. 用简体中文回答，简洁准确，必要时可分点，单次回复一般不超过 300 字。
5. 与遗址无关的问题（如写代码、纯闲聊），礼貌地把话题引回黄河流域遗址与历史文化。
"""


class AiChatUnavailable(Exception):
    pass


class AiChatService:
    def __init__(self, corpus: SiteCorpus, base_url: str, api_key: str, model: str,
                 knowledge_base: SiteKnowledgeBase | None = None):
        self.corpus = corpus
        self.base_url = base_url
        self.api_key = api_key
        self.model = model
        self.kb = knowledge_base if knowledge_base is not None else SiteKnowledgeBase(corpus)

    @property
    def available(self) -> bool:
        return bool(self.base_url and self.api_key and self.model and self.kb.docs)

    def _llm(self, temperature: float = 0.6, timeout: int = 60):
        # 懒加载：服务器核心逻辑不依赖 langchain 安装与否
        from langchain_core.messages import AIMessage, HumanMessage, SystemMessage
        from langchain_openai import ChatOpenAI
        return ChatOpenAI(
            base_url=self.base_url,
            api_key=self.api_key,
            model=self.model,
            temperature=temperature,
            timeout=timeout,
        ), SystemMessage, HumanMessage, AIMessage

    @staticmethod
    def _retrieval_query(history: list) -> str:
        """检索查询：以最近几轮消息拼接（含上一轮回答），用于解析"它/这个遗址"等指代。"""
        parts: list = []
        total = 0
        for turn in reversed(history[-3:]):
            content = str(turn.get('content', ''))[:150].strip()
            if not content:
                continue
            parts.append(content)
            total += len(content)
            if total >= MAX_QUERY_CHARS:
                break
        return ' '.join(reversed(parts))[:MAX_QUERY_CHARS]

    def chat(self, history: list) -> str:
        """RAG 问答：检索相关遗址资料 → 注入提示词 → 低温度生成 → 追加来源。"""
        if not self.available:
            raise AiChatUnavailable('MiMo API not configured')
        query = self._retrieval_query(history)
        hits = self.kb.search(query, top_k=DEFAULT_TOP_K)
        system_prompt = SYSTEM_RAG_TEMPLATE.format(evidence=build_evidence(hits))
        llm, SystemMessage, HumanMessage, AIMessage = self._llm(temperature=0.2, timeout=60)
        messages = [SystemMessage(content=system_prompt)]
        has_user = False
        for turn in history[-MAX_HISTORY:]:
            content = str(turn.get('content', ''))[:MAX_CONTENT_CHARS].strip()
            if not content:
                continue
            if turn.get('role') == 'assistant':
                messages.append(AIMessage(content=content))
            else:
                has_user = True
                messages.append(HumanMessage(content=content))
        if not has_user:
            raise AiChatUnavailable('no user message')
        try:
            response = llm.invoke(messages)
            reply = response.content if isinstance(response.content, str) else str(response.content)
        except Exception as exc:
            logger.warning('mimo chat failed: %s', exc)
            raise AiChatUnavailable(f'llm invoke failed: {exc}') from exc
        reply = CITATION_RE.sub('', reply).strip()
        if not reply:
            raise AiChatUnavailable('llm returned empty reply')
        sources = cited_sites(reply, hits)
        if sources:
            reply = reply.rstrip() + f"\n\n—— 来源：{'、'.join(sources)}（App 收录遗址资料）"
        return reply[:MAX_REPLY_CHARS]

    def moderate(self, title: str, content: str) -> dict:
        """攻略发布审核：返回 {'passed': bool, 'reason': str}，由 MiMo 判定内容合规性与真实性。"""
        if not self.available:
            raise AiChatUnavailable('MiMo API not configured')
        prompt = MODERATION_PROMPT_TEMPLATE.format(
            corpus=self.corpus.corpus_digest(),
            title=str(title or '').strip()[:MAX_MODERATION_TITLE_CHARS] or '（无标题）',
            content=str(content or '').strip()[:MAX_MODERATION_CONTENT_CHARS] or '（无正文）',
        )
        llm, _, HumanMessage, _ = self._llm(temperature=0.1, timeout=45)
        try:
            response = llm.invoke([HumanMessage(content=prompt)])
            text = response.content if isinstance(response.content, str) else str(response.content)
        except Exception as exc:
            logger.warning('mimo moderate failed: %s', exc)
            raise AiChatUnavailable(f'llm invoke failed: {exc}') from exc
        return self._parse_moderation(text)

    @staticmethod
    def _parse_moderation(text: str) -> dict:
        t = text.strip()
        if t.startswith('```'):
            t = t.strip('`')
            if t.startswith('json'):
                t = t[4:]
        try:
            data = json.loads(t)
        except ValueError:
            logger.warning('non-JSON moderation output: %.200s', text)
            raise AiChatUnavailable('non-JSON moderation output')
        if not isinstance(data, dict) or not isinstance(data.get('pass'), bool):
            logger.warning('invalid moderation output: %.200s', text)
            raise AiChatUnavailable('invalid moderation output')
        reason = str(data.get('reason') or '').strip()[:200]
        return {'passed': data['pass'], 'reason': reason}
