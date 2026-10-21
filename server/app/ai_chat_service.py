"""AI 对话服务：基于 MiMo（OpenAI 兼容接口）的遗址问答助手。

将 35 处遗址的资料作为系统提示词上下文，结合用户多轮对话历史，
由大模型回答与遗址相关的问题。通过 LangChain（langchain_openai）
调用 MiMo，与推荐服务共用同一套 OpenAI 兼容配置。
"""

import json
import logging
import re

from recommend_service import SiteCorpus

logger = logging.getLogger('hhjy.ai_chat')

MAX_HISTORY = 20
MAX_CONTENT_CHARS = 2000
MAX_REPLY_CHARS = 4000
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

SYSTEM_TEMPLATE = """你是「黄河记忆」App 的 AI 遗址讲解助手。App 收录了以下 {total} 处黄河流域遗址：

{corpus}

请遵守：
1. 优先依据上面清单中的遗址资料回答；清单之外的遗址可结合常识简要回答，但需说明该遗址不在 App 收录范围内。
2. 用简体中文回答，简洁准确，必要时可分点，单次回复一般不超过 300 字。
3. 与遗址无关的问题（如写代码、纯闲聊），礼貌地把话题引回黄河流域遗址与历史文化。
4. 涉及遗址时可介绍它的年代、类型、所在城市与参观价值。
"""


class AiChatUnavailable(Exception):
    pass


class AiChatService:
    def __init__(self, corpus: SiteCorpus, base_url: str, api_key: str, model: str):
        self.corpus = corpus
        self.base_url = base_url
        self.api_key = api_key
        self.model = model
        self._system_prompt: str | None = None

    @property
    def available(self) -> bool:
        return bool(self.base_url and self.api_key and self.model)

    def system_prompt(self) -> str:
        if self._system_prompt is None:
            self._system_prompt = SYSTEM_TEMPLATE.format(
                total=len(self.corpus.by_id),
                corpus=self.corpus.corpus_digest(),
            )
        return self._system_prompt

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

    def chat(self, history: list) -> str:
        """history: [{'role': 'user'|'assistant', 'content': str}, ...]"""
        if not self.available:
            raise AiChatUnavailable('MiMo API not configured')
        llm, SystemMessage, HumanMessage, AIMessage = self._llm()
        messages = [SystemMessage(content=self.system_prompt())]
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
