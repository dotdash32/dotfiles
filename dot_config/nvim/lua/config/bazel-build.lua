-- Async bazel build / test -> quickfix
--
-- :BazelBuild [target]   Run `bazel build <target>` in the aircam workspace off
--                        the main loop and parse errors into the quickfix list.
--                        Defaults to the last build target used.
-- :BazelTest  [target]   Same, but `bazel test <target>`. Defaults to the last
--                        test target used (must be given at least once).
-- <leader>Bb             Rebuild the last build target.
-- <leader>Bt             Re-run the last test target.
--
-- Only one bazel job runs at a time (bazel serializes on the workspace lock
-- anyway). Navigate results with :cnext / :cprev; :copen / :cclose toggle it.

local M = {}

local BAZEL_WORKSPACE = "/home/skydio/aircam"
local DEFAULT_BUILD_TARGET = "//embedded/boards/airhawk_w17:airhawk_w17_proto4.flash"

-- Last target used per verb; test has no built-in default (targets vary a lot),
-- so it must be supplied at least once via :BazelTest <target>.
local last = {
  build = DEFAULT_BUILD_TARGET,
  test = nil,
}

-- errorformat: clang/gcc diagnostics + bazel's "ERROR: <file>:l:c:" lines.
-- Compile errors surface the same way for build and test; test *failures*
-- (assertion output) aren't file:line and won't populate quickfix — read those
-- from the copen'd bazel output / the printed test.log path.
local BAZEL_EFM = table.concat({
  "%EERROR: %f:%l:%c: %m",   -- bazel BUILD/loading errors
  "%f:%l:%c: %trror: %m",    -- clang/gcc:  file:line:col: error: ...
  "%f:%l:%c: %tarning: %m",  -- clang/gcc:  file:line:col: warning: ...
  "%f:%l:%c: %tote: %m",     -- clang/gcc:  file:line:col: note: ...
  "%-G%.%#",                 -- swallow everything else
}, ",")

local job_running = false
local job_verb = nil         -- "build" or "test" while running
local job_start = 0          -- vim.uv.now() at launch, ms
local heartbeat = nil        -- repeating timer that pings while running

-- Whole seconds elapsed since the job started.
local function elapsed_s()
  return math.floor((vim.uv.now() - job_start) / 1000)
end

-- Statusline-friendly indicator: "⟳ bazel test 12s" while running, "" otherwise.
function M.status()
  if not job_running then return "" end
  return string.format("⟳ bazel %s %ds", job_verb, elapsed_s())
end

-- verb: "build" or "test"
local function run_bazel(verb, target)
  if job_running then
    vim.notify(string.format("bazel %s already running (%ds)", job_verb, elapsed_s()), vim.log.levels.WARN)
    return
  end
  target = (target and target ~= "") and target or last[verb]
  if not target or target == "" then
    vim.notify(string.format("no bazel %s target yet — run :Bazel%s <target>", verb, verb == "test" and "Test" or "Build"), vim.log.levels.WARN)
    return
  end
  last[verb] = target
  job_running = true
  job_verb = verb
  job_start = vim.uv.now()

  local out = {}
  local function collect(_, data)
    if data then vim.list_extend(out, data) end
  end

  -- Heartbeat: every 15s, remind that it's still running with elapsed time.
  heartbeat = vim.uv.new_timer()
  heartbeat:start(15000, 15000, vim.schedule_wrap(function()
    if job_running then
      vim.notify(string.format("bazel %s still running (%ds)…", verb, elapsed_s()), vim.log.levels.INFO)
    end
  end))

  vim.notify(string.format("bazel %s %s", verb, target), vim.log.levels.INFO)
  vim.fn.jobstart({ "bazel", verb, target }, {
    cwd = BAZEL_WORKSPACE,
    stdout_buffered = true,
    stderr_buffered = true,
    on_stdout = collect,
    on_stderr = collect,
    on_exit = function(_, code)
      local took = elapsed_s()
      job_running = false
      job_verb = nil
      if heartbeat then
        heartbeat:stop()
        heartbeat:close()
        heartbeat = nil
      end
      vim.schedule(function()
        local title = string.format("bazel %s %s (%ds)", verb, target, took)
        vim.fn.setqflist({}, " ", { title = title, lines = out, efm = BAZEL_EFM })
        -- Resolve relative compiler paths against the workspace root so
        -- quickfix jumps land on the right file regardless of nvim's cwd.
        local items = vim.fn.getqflist()
        for _, it in ipairs(items) do
          if it.bufnr and it.bufnr > 0 then
            local name = vim.fn.bufname(it.bufnr)
            if name ~= "" and not name:match("^/") then
              it.filename = BAZEL_WORKSPACE .. "/" .. name
              it.bufnr = nil
            end
          end
        end
        vim.fn.setqflist({}, "r", { title = title, items = items })
        if code == 0 then
          vim.cmd("cclose")
          vim.notify(string.format("bazel %s OK (%ds)", verb, took), vim.log.levels.INFO)
        else
          vim.cmd("copen")
          vim.notify(string.format("bazel %s failed (exit %d, %ds)", verb, code, took), vim.log.levels.ERROR)
        end
      end)
    end,
  })
end

function M.setup()
  vim.api.nvim_create_user_command("BazelBuild", function(o) run_bazel("build", o.args) end, {
    nargs = "?",
    complete = "file",
    desc = "Async bazel build in aircam -> quickfix",
  })
  vim.api.nvim_create_user_command("BazelTest", function(o) run_bazel("test", o.args) end, {
    nargs = "?",
    complete = "file",
    desc = "Async bazel test in aircam -> quickfix",
  })
  vim.keymap.set("n", "<leader>Bb", function() run_bazel("build") end, { desc = "Bazel build (last target)" })
  vim.keymap.set("n", "<leader>Bt", function() run_bazel("test") end, { desc = "Bazel test (last target)" })

  vim.api.nvim_create_user_command("BazelStatus", function()
    if job_running then
      vim.notify(string.format("bazel %s running: %ds (%s)", job_verb, elapsed_s(), last[job_verb]), vim.log.levels.INFO)
    else
      vim.notify("bazel: idle", vim.log.levels.INFO)
    end
  end, { desc = "Show whether a bazel build/test is running + elapsed time" })
end

M.setup()

return M
