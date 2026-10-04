import { relationalStore } from '@kit.ArkData';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { SiteRepository } from '../repository/SiteRepository';
import { Site } from '../model/Site';

const TAG = 'RecommendService';

export interface UserFeature {
  era: string;
  type: string;
  city: string;
  eraWeight: number;
  typeWeight: number;
  cityWeight: number;
}

interface FeatureWeight {
  value: string;
  weight: number;
}

interface ScoredSite {
  site: Site;
  score: number;
}

interface EraGroup {
  era: string;
  sites: Site[];
  topScore: number;
}

function diversifyByEra(scored: ScoredSite[], k: number): Site[] {
  const groups: EraGroup[] = [];
  for (let i = 0; i < scored.length; i++) {
    const era: string = scored[i].site.era;
    let group: EraGroup | undefined = undefined;
    for (let j = 0; j < groups.length; j++) {
      if (groups[j].era === era) {
        group = groups[j];
        break;
      }
    }
    if (group === undefined) {
      const next: EraGroup = { era: era, sites: [scored[i].site], topScore: scored[i].score };
      groups.push(next);
    } else {
      group.sites.push(scored[i].site);
    }
  }
  const limit: number = Math.max(1, Math.min(k, scored.length));
  const result: Site[] = [];
  let round = 0;
  while (result.length < limit) {
    let added: boolean = false;
    for (let j = 0; j < groups.length && result.length < limit; j++) {
      const sites: Site[] = groups[j].sites;
      if (round < sites.length) {
        result.push(sites[round]);
        added = true;
      }
    }
    if (!added) {
      break;
    }
    round++;
  }
  return result;
}

function addWeight(list: FeatureWeight[], value: string, weight: number): void {
  for (let i = 0; i < list.length; i++) {
    if (list[i].value === value) {
      list[i].weight += weight;
      return;
    }
  }
  list.push({ value: value, weight: weight });
}

function findTop(list: FeatureWeight[]): FeatureWeight {
  let best: FeatureWeight = { value: '', weight: 0 };
  for (let i = 0; i < list.length; i++) {
    if (list[i].weight > best.weight) {
      best = list[i];
    }
  }
  return best;
}

export function computeScore(feature: UserFeature, site: Site): number {
  const userValues: string[] = [];
  if (feature.era !== '') {
    userValues.push(feature.era);
  }
  if (feature.type !== '') {
    userValues.push(feature.type);
  }
  if (feature.city !== '') {
    userValues.push(feature.city);
  }
  if (userValues.length === 0) {
    return 0;
  }
  const siteValues: string[] = [site.era, site.type, site.city];
  let inter = 0;
  for (let i = 0; i < userValues.length; i++) {
    if (siteValues.includes(userValues[i])) {
      inter++;
    }
  }
  const union: number = userValues.length + siteValues.length - inter;
  const jaccard: number = union === 0 ? 0 : inter / union;
  const userVec: number[] = [];
  const siteVec: number[] = [];
  if (feature.era !== '') {
    userVec.push(feature.eraWeight);
    siteVec.push(site.era === feature.era ? 1 : 0);
  }
  if (feature.type !== '') {
    userVec.push(feature.typeWeight);
    siteVec.push(site.type === feature.type ? 1 : 0);
  }
  if (feature.city !== '') {
    userVec.push(feature.cityWeight);
    siteVec.push(site.city === feature.city ? 1 : 0);
  }
  let dot = 0;
  let userNorm = 0;
  let siteNorm = 0;
  for (let i = 0; i < userVec.length; i++) {
    dot += userVec[i] * siteVec[i];
    userNorm += userVec[i] * userVec[i];
    siteNorm += siteVec[i] * siteVec[i];
  }
  const denom: number = Math.sqrt(userNorm) * Math.sqrt(siteNorm);
  const cosine: number = denom === 0 ? 0 : dot / denom;
  return 0.6 * jaccard + 0.4 * cosine;
}

export class RecommendService {
  private store: relationalStore.RdbStore;

  constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  async recordAction(siteId: number, action: string): Promise<void> {
    const bucket: relationalStore.ValuesBucket = {
      'site_id': siteId,
      'action': action,
      'ts': Date.now()
    };
    try {
      await this.store.insert('behavior_logs', bucket);
    } catch (error) {
      hilog.error(0x0000, TAG, 'recordAction failed: %{public}s', JSON.stringify(error));
    }
  }

  async buildUserFeature(): Promise<UserFeature> {
    const feature: UserFeature = {
      era: '', type: '', city: '', eraWeight: 0, typeWeight: 0, cityWeight: 0
    };
    const sql: string = 'SELECT s.era, s.type, s.city, b.action FROM behavior_logs b ' +
      'JOIN sites s ON s.id = b.site_id';
    const resultSet: relationalStore.ResultSet = await this.store.querySql(sql, []);
    const eraWeights: FeatureWeight[] = [];
    const typeWeights: FeatureWeight[] = [];
    const cityWeights: FeatureWeight[] = [];
    try {
      while (resultSet.goToNextRow()) {
        const era: string = resultSet.getString(resultSet.getColumnIndex('era'));
        const type: string = resultSet.getString(resultSet.getColumnIndex('type'));
        const city: string = resultSet.getString(resultSet.getColumnIndex('city'));
        const action: string = resultSet.getString(resultSet.getColumnIndex('action'));
        const weight: number = action === 'favorite' ? 2 : 1;
        addWeight(eraWeights, era, weight);
        addWeight(typeWeights, type, weight);
        addWeight(cityWeights, city, weight);
      }
    } finally {
      resultSet.close();
    }
    const topEra: FeatureWeight = findTop(eraWeights);
    const topType: FeatureWeight = findTop(typeWeights);
    const topCity: FeatureWeight = findTop(cityWeights);
    feature.era = topEra.value;
    feature.type = topType.value;
    feature.city = topCity.value;
    feature.eraWeight = topEra.weight;
    feature.typeWeight = topType.weight;
    feature.cityWeight = topCity.weight;
    return feature;
  }

  async getRecommendations(k: number): Promise<Site[]> {
    const feature: UserFeature = await this.buildUserFeature();
    const interacted: number[] = [];
    const rs: relationalStore.ResultSet =
      await this.store.querySql('SELECT DISTINCT site_id FROM behavior_logs', []);
    try {
      while (rs.goToNextRow()) {
        interacted.push(rs.getLong(rs.getColumnIndex('site_id')));
      }
    } finally {
      rs.close();
    }
    const repo: SiteRepository = new SiteRepository(this.store);
    const all: Site[] = await repo.querySites({});
    const scored: ScoredSite[] = [];
    for (let i = 0; i < all.length; i++) {
      if (interacted.includes(all[i].id)) {
        continue;
      }
      const score: number = computeScore(feature, all[i]);
      scored.push({ site: all[i], score: score });
    }
    scored.sort((a: ScoredSite, b: ScoredSite): number => b.score - a.score);
    return diversifyByEra(scored, k);
  }
}
