// Worker 入口：主模組只能有 default export（其他具名 export 會被當成 entrypoint）。
// 程式都在 core.js（推播在 push.js）。
import { handle, scheduled } from "./core.js";

export default {
  fetch: (request, env, ctx) => handle(request, env, ctx),
  // 每小時：Muse 送來 12 小時還沒確認的班表催一次（沒接推播時什麼都不做）
  scheduled: (event, env, ctx) => ctx.waitUntil(scheduled(env)),
};
