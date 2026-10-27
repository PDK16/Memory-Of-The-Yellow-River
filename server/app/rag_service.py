
import logging
import math
import re

logger = logging.getLogger('hhjy.rag')

DEFAULT_TOP_K = 4
BM25_K1 = 1.5
BM25_B = 0.75
NAME_BOOST = 8.0
MAX_QUERY_CHARS = 400
MAX_EVIDENCE_CHARS = 6000

_CJK_RE = re.compile(r'[\u4e00-\u9fff]+')
_WORD_RE = re.compile(r'[A-Za-z0-9]+')


def tokenize(text: str) -> list:
    tokens: list = []
    for run in _CJK_RE.findall(text or ''):
        if len(run) == 1:
            tokens.append(run)
        else:
            tokens.extend(run[i:i + 2] for i in range(len(run) - 1))
    tokens.extend(w.lower() for w in _WORD_RE.findall(text or ''))
    return tokens


class SiteKnowledgeBase:

    def __init__(self, corpus):
        self.corpus = corpus
        self.docs = []
        for site_id in sorted(corpus.by_id):
            site = corpus.by_id[site_id]
            self.docs.append({
                'site_id': site_id,
                'name': site['name'],
                'text': self._document(site),
            })
        self._doc_tokens = []
        self._doc_len = []
        self._df = {}
        self._avg_len = 1.0
        self._build_index()

    @staticmethod
    def _document(site: dict) -> str:
        parts = [
            f"遗址名称：{site['name']}",
            f"年代：{site['era']}",
            f"类型：{site['type']}",
            f"所在城市：{site['city']}",
            f"简介：{site.get('intro_full') or site['intro']}",
        ]
        if site.get('archaeology'):
            parts.append(f"考古发现：{site['archaeology']}")
        if site.get('events'):
            parts.append(f"大事记：{site['events']}")
        if site.get('tourism'):
            parts.append(f"旅游信息：{site['tourism']}")
        return '\n'.join(parts)

    def _build_index(self):
        for doc in self.docs:
            tokens = tokenize(doc['text']) + tokenize(doc['name'])
            tf_tokens = set(tokens)
            self._doc_tokens.append(tokens)
            self._doc_len.append(len(tokens))
            for t in tf_tokens:
                self._df[t] = self._df.get(t, 0) + 1
        if self.docs:
            self._avg_len = sum(self._doc_len) / len(self.docs)

    @staticmethod
    def _aliases(name: str) -> list:
        aliases = [name] if name else []
        if name.endswith('遗址') and len(name) > 2:
            aliases.append(name[:-2])
        return aliases

    def search(self, query: str, top_k: int = DEFAULT_TOP_K) -> list:
        if not self.docs or not query:
            return []
        q_tokens = tokenize(query[:MAX_QUERY_CHARS])
        n = len(self.docs)
        scores = []
        for i in range(n):
            tokens = self._doc_tokens[i]
            tf = {}
            for t in tokens:
                tf[t] = tf.get(t, 0) + 1
            dl = self._doc_len[i]
            score = 0.0
            for qt in q_tokens:
                f = tf.get(qt, 0)
                if not f:
                    continue
                df = self._df.get(qt, 0)
                idf = math.log(1 + (n - df + 0.5) / (df + 0.5))
                score += idf * (f * (BM25_K1 + 1)) / (
                    f + BM25_K1 * (1 - BM25_B + BM25_B * dl / self._avg_len))
            for alias in self._aliases(self.docs[i]['name']):
                if len(alias) >= 2 and alias in query:
                    score += NAME_BOOST
                    break
            scores.append(score)
        ranked = sorted(range(n), key=lambda i: scores[i], reverse=True)
        hits = []
        for i in ranked[:max(top_k, 1)]:
            if scores[i] <= 0:
                continue
            hits.append({
                'site_id': self.docs[i]['site_id'],
                'name': self.docs[i]['name'],
                'text': self.docs[i]['text'],
            })
        return hits


def build_evidence(hits: list) -> str:
    blocks = []
    total = 0
    for idx, hit in enumerate(hits, start=1):
        block = f"【资料{idx}】\n{hit['text']}"
        if total + len(block) > MAX_EVIDENCE_CHARS:
            break
        blocks.append(block)
        total += len(block)
    if not blocks:
        return '（本次未检索到与问题相关的遗址资料）'
    return '\n\n'.join(blocks)


def cited_sites(reply: str, hits: list) -> list:
    names = []
    for hit in hits:
        name = hit['name']
        matched = False
        for alias in SiteKnowledgeBase._aliases(name):
            if len(alias) >= 2 and alias in reply:
                matched = True
                break
        if matched:
            names.append(name)
    return names
