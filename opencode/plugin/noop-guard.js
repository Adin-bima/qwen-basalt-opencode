// OpenCode plugin: refuse Code Mode `execute` calls that only return a literal.
// Local models (Qwen) call `return "end"` believing it ends the turn. Every tool call starts another step
// instead, so the session loops at full context (136 such calls in 20 minutes in one real session).
// The refusal tells the model how to stop.
// One default export serves both OpenCode lines: V1 calls server(), V2 calls setup(ctx).

const NO_OP_CODE = /^\s*(?:return\s*(?:(["'`])[^"'`]*\1|null|undefined|true|false|-?\d+(?:\.\d+)?)?\s*;?)?\s*$/;
const NO_OP_MESSAGE =
   'Refused: this execute call does nothing. A tool call never ends your turn; it starts another step. ' +
   'To stop or to wait for a background job, end your reply with plain text and NO tool call: ' +
   'background results are delivered to you when they finish. ' +
   'To wait on purpose, run one blocking shell command with a timeout instead.';

function checkNoOp(tool, args) {
   if (tool !== 'execute') return;
   const code = args?.code;
   if (typeof code === 'string' && NO_OP_CODE.test(code)) throw new Error(NO_OP_MESSAGE);
}

export default {
   id: 'qwen.noop-guard',

   // V2
   async setup(ctx) {
      await ctx.tool.hook('execute.before', (event) => checkNoOp(event.tool, event.input));
   },

   // V1
   async server() {
      return {
         'tool.execute.before': async (input, output) => checkNoOp(input.tool, output.args),
      };
   },
};
