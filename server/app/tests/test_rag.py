"""RAG 检索（SiteKnowledgeBase）与云端知识库加载测试：不依赖 MySQL / MiMo API。"""

import json
import sys
from pathlib import Path

APP_DIR = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(APP_DIR))

from rag_service import (SiteKnowledgeBase, build_evidence, cited_sites,
                         tokenize)
from recommend_service import SiteCorpus, load_site_corpus

SITES_SEED = APP_DIR.parents[1] / 'entry' / 'src' / 'main' / 'resources' / 'rawfile' / 'sites_seed.json'


def _kb() -> SiteKnowledgeBase:
    return SiteKnowledgeBase(SiteCorpus(SITES_SEED))


def test_tokenize_chinese_bigrams():
    assert tokenize('仰韶村') == ['仰韶', '韶村']
    assert tokenize('D2') == ['d2']
    assert tokenize('河') == ['河']


def test_search_by_full_name():
    kb = _kb()
    hits = kb.search('二里头遗址是什么年代的？', top_k=3)
    assert hits, 'should retrieve at least one site'
    assert hits[0]['name'] == '二里头遗址'


def test_search_by_short_alias():
    kb = _kb()
    hits = kb.search('仰韶村在哪里？', top_k=3)
    assert hits and hits[0]['name'] == '仰韶村遗址'


def test_search_unrelated_question_still_returns_sites():
    kb = _kb()
    hits = kb.search('帮我写一段Python代码', top_k=4)
    # 无关问题可能检索不到强相关资料，检索层不应崩溃
    assert isinstance(hits, list)


def test_evidence_contains_facts_and_bounded():
    kb = _kb()
    hits = kb.search('龙门石窟的开凿年代和位置', top_k=4)
    evidence = build_evidence(hits)
    assert '龙门石窟' in evidence
    assert len(evidence) <= 6000


def test_evidence_empty_hits_placeholder():
    assert '未检索到' in build_evidence([])


def test_cited_sites_matches_reply_text():
    hits = [{'site_id': 12, 'name': '龙门石窟', 'text': ''},
            {'site_id': 1, 'name': '仰韶村遗址', 'text': ''}]
    reply = '龙门石窟位于河南省洛阳市。仰韶村的彩陶也非常有名。'
    assert cited_sites(reply, hits) == ['龙门石窟', '仰韶村遗址']


def test_document_contains_full_fields():
    kb = _kb()
    doc = kb.docs[0]
    assert doc['site_id'] == 1
    for key in ('遗址名称', '年代', '类型', '所在城市', '简介'):
        assert key in doc['text']


def test_load_site_corpus_cloud_download_and_cache(tmp_path):
    # file:// 模拟云端知识库地址：拉取成功并写入缓存
    corpus = load_site_corpus(SITES_SEED.as_uri(), tmp_path / 'cache.json', SITES_SEED)
    assert len(corpus.by_id) == 35
    assert (tmp_path / 'cache.json').is_file()


def test_load_site_corpus_cloud_down_uses_cache(tmp_path):
    # 云端不可达时回退本地缓存（云端上次成功拉取的内容）
    cache = tmp_path / 'cache.json'
    cache.write_text(json.dumps(
        [{'name': '测试遗址', 'era': '测试年代', 'type': '测试类型',
          'city': '测试城市', 'intro': '测试简介'}],
        ensure_ascii=False), encoding='utf-8')
    corpus = load_site_corpus('http://127.0.0.1:1/none.json', cache, SITES_SEED)
    assert len(corpus.by_id) == 1
    assert corpus.by_id[1]['name'] == '测试遗址'


def test_load_site_corpus_all_down_falls_back_to_seed(tmp_path):
    # 云端与缓存均不可用时回退随包种子
    corpus = load_site_corpus('http://127.0.0.1:1/none.json',
                              tmp_path / 'missing.json', SITES_SEED)
    assert len(corpus.by_id) == 35


def test_load_site_corpus_empty_url_uses_seed(tmp_path):
    # 未配置云端地址：直接使用随包种子
    corpus = load_site_corpus('', tmp_path / 'cache.json', SITES_SEED)
    assert len(corpus.by_id) == 35
