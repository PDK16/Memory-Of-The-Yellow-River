# 团队签名配置说明（重要）

## 为什么我打开项目会报签名错误？

签名配置（证书、密钥）是**每台电脑本地生成**的，之前仓库里的 `build-profile.json5` 写死了原开发者电脑的绝对路径（`C:\Users\...\.ohos\config\...`），在其他人的电脑上不存在，所以项目无法构建。

现在签名配置已从仓库中移除，每位开发者需要在自己电脑上生成一次本地签名（只需做一次）。

## 首次打开项目的步骤

1. 用 DevEco Studio 打开本项目
2. 菜单栏：`File → Project Structure → Signing Configs`
3. 勾选 **"Automatically generate signature"（自动生成签名）**
4. 登录华为账号，等待签名自动生成完成（状态变为对勾）
5. 点击 `OK` 保存，即可正常构建、运行

## 环境要求

需安装与项目匹配的 SDK：

- `targetSdkVersion: 26.0.0`
- `compatibleSdkVersion: 6.1.1(24)`

若缺失，在 `DevEco Studio → Settings → SDK` 页面安装对应版本，否则项目可能无法打开。

## ⚠️ 提交代码前必读

启用自动签名后，DevEco Studio 会把**你本机的签名路径和密码**写回 `build-profile.json5`。

**提交代码时不要把该文件的签名改动传回仓库**，否则别人又会遇到同样的打不开问题：

- 提交前检查 `git diff build-profile.json5`
- 如果 diff 中出现 `signingConfigs` 相关内容，请还原后再提交：

```bash
git checkout -- build-profile.json5
```

## 排查历史

- 问题：队友克隆项目后无法打开/构建，报错指向 `C:\Users\12425\.ohos\config\` 下的证书文件
- 根因：DevEco「自动签名」将本机绝对路径与本机加密密码写入了共享配置文件并提交
- 修复：从 `build-profile.json5` 移除 `signingConfigs` 及产品中的 `signingConfig` 引用，签名改由每位开发者本地生成
