"""AI 对话服务：基于 MiMo（OpenAI 兼容接口）的遗址问答助手。

将 35 处遗址的资料作为系统提示词上下文，结合用户多轮对话历史，
由大模型回答与遗址相关的问题。通过 LangChain（langchain_openai）
调用 MiMo，与推荐服务共用同一套 OpenAI 兼容配置。
"""

import logging
import re

from recommend_service import SiteCorpus

logger = logging.getLogger('hhjy.ai_chat')

MAX_HISTORY = 20
MAX_CONTENT_CHARS = 2000
MAX_REPLY_CHARS = 4000

# 清理 MiMo 回复中的引用角标，如 "仰韶村遗址[1]"
CITATION_RE = re.compile(r'\[\d+\]')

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

    def _llm(self):
        # 懒加载：服务器核心逻辑不依赖 langchain 安装与否
        from langchain_core.messages import AIMessage, HumanMessage, SystemMessage
        from langchain_openai import ChatOpenAI
        return ChatOpenAI(
            base_url=self.base_url,
            api_key=self.api_key,
            model=self.model,
            temperature=0.6,
            timeout=60,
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
