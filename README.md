# Model Office V2

Model Office V2 is a clean Flutter rebuild. The V2 application source is maintained directly in this repository; it does not unpack the legacy Flutter source archive or apply legacy Python screen patches.

## Product foundation

- Visual direction: Calm Workspace — soft surfaces, restrained translucency, clear typography and generous spacing.
- Primary navigation: 工作台 / 会话 / 任务 / 档案.
- Member management lives under 设置, not in primary navigation.
- Member management sections: 全部成员 / API 配置 / 模型管理.
- Conversations are real: one persistent single chat per member, group chats with @-targeted or parallel all-member replies, and a host summary that never replaces original member output. History persists on device; long-press copies any message or error in full.
- Task execution snapshots feed the archive page and workspace recent activity; failed members can be retried individually or all at once.
- All text inputs must use the ordinary system keyboard and preserve normal IME, clipboard, selection and paste behavior.

## Build

GitHub Actions creates the Android platform around the committed Flutter source, runs static analysis and widget tests, then builds the release APK.

The legacy source archive and legacy patch scripts are retained in repository history for reference only. They are not part of the V2 build path.
