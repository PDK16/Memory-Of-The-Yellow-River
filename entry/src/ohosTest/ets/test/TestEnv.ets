import { abilityDelegatorRegistry } from '@kit.TestKit';
import { relationalStore } from '@kit.ArkData';
import { common, UIAbility } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { DbHelper } from '../../../main/ets/repository/DbHelper';

const TAG = 'TestEnv';

let testStorePromise: Promise<relationalStore.RdbStore> | undefined = undefined;

export function getTestStore(): Promise<relationalStore.RdbStore> {
  const existing: Promise<relationalStore.RdbStore> | undefined = testStorePromise;
  if (existing !== undefined) {
    return existing;
  }
  const delegator: abilityDelegatorRegistry.AbilityDelegator =
    abilityDelegatorRegistry.getAbilityDelegator();
  const created: Promise<relationalStore.RdbStore> = delegator.getCurrentTopAbility()
    .then((ability: UIAbility) => {
      try {
        const moduleContext: common.Context = ability.context.createModuleContext('entry');
        return moduleContext;
      } catch (error) {
        hilog.warn(0x0000, TAG, 'createModuleContext failed: %{public}s', JSON.stringify(error));
        return ability.context;
      }
    })
    .then((context: common.Context) => DbHelper.getTestStore(context));
  testStorePromise = created;
  return created;
}
