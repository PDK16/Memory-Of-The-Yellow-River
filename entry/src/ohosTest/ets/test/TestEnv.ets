import { abilityDelegatorRegistry } from '@kit.TestKit';
import { relationalStore } from '@kit.ArkData';
import { common, UIAbility } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { DbHelper } from '../../../main/ets/repository/DbHelper';

const TAG = 'TestEnv';

let testContextPromise: Promise<common.Context> | undefined = undefined;
let testStorePromise: Promise<relationalStore.RdbStore> | undefined = undefined;

export function getTestContext(): Promise<common.Context> {
  const existing: Promise<common.Context> | undefined = testContextPromise;
  if (existing !== undefined) {
    return existing;
  }
  const delegator: abilityDelegatorRegistry.AbilityDelegator =
    abilityDelegatorRegistry.getAbilityDelegator();
  const created: Promise<common.Context> = delegator.getCurrentTopAbility()
    .then((ability: UIAbility) => {
      try {
        const moduleContext: common.Context = ability.context.createModuleContext('entry');
        return moduleContext;
      } catch (error) {
        hilog.warn(0x0000, TAG, 'createModuleContext failed: %{public}s', JSON.stringify(error));
        return ability.context;
      }
    });
  testContextPromise = created;
  return created;
}

export function getTestStore(): Promise<relationalStore.RdbStore> {
  const existing: Promise<relationalStore.RdbStore> | undefined = testStorePromise;
  if (existing !== undefined) {
    return existing;
  }
  const created: Promise<relationalStore.RdbStore> = getTestContext()
    .then((context: common.Context) => DbHelper.getTestStore(context));
  testStorePromise = created;
  return created;
}
