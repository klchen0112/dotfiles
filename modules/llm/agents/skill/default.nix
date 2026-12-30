{ inputs, ... }:
{
  # Declarative agent skill management via agent-skills-nix.
  # Syncs flat SKILL.md directories (<dest>/<skill>/SKILL.md) so one-level scanners like Antigravity (agy) discover them.

  flake-file.inputs = {
    agent-skills-nix = {
      url = "github:Kyure-A/agent-skills-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    wondelai-skills = {
      url = "github:wondelai/skills";
      flake = false;
    };
    mattpocock-skills = {
      url = "github:mattpocock/skills";
      flake = false;
    };
    emacs-skills = {
      url = "github:xenodium/emacs-skills";
      flake = false;
    };
    ponytail-skills = {
      url = "github:DietrichGebert/ponytail";
      flake = false;
    };
    archify-skills = {
      url = "github:tt-a1i/archify";
      flake = false;
    };
  };

  den.aspects.skill.homeManager =
    { pkgs, ... }:
    {
      imports = [
        inputs.agent-skills-nix.homeManagerModules.default
      ];
      home.packages = with pkgs; [ bun ];
      programs.agent-skills = {
        enable = true;

        sources = {
          # 不设 idPrefix，且全部按 filter.maxDepth = 1 扁平发现，确保生成 <dest>/<skill>/SKILL.md（1 层结构），
          # 兼容只扫描一层的 Antigravity (agy) 等 agent。
          wondelai = {
            path = inputs.wondelai-skills.outPath;
            subdir = ".";
            filter.maxDepth = 1; # top-level directories are skills; skip .claude/.cursor etc.
          };

          mattpocock-engineering = {
            path = inputs.mattpocock-skills.outPath;
            subdir = "skills/engineering";
            filter.maxDepth = 1;
          };

          mattpocock-productivity = {
            path = inputs.mattpocock-skills.outPath;
            subdir = "skills/productivity";
            filter.maxDepth = 1;
          };

          mattpocock-in-progress = {
            path = inputs.mattpocock-skills.outPath;
            subdir = "skills/in-progress";
            filter.maxDepth = 1;
          };

          mattpocock-misc = {
            path = inputs.mattpocock-skills.outPath;
            subdir = "skills/misc";
            filter.maxDepth = 1;
          };

          emacs-skills = {
            path = inputs.emacs-skills.outPath;
            subdir = "skills";
            filter.maxDepth = 1;
          };

          ponytail = {
            path = inputs.ponytail-skills.outPath;
            subdir = "skills";
            filter.maxDepth = 1;
          };

          archify = {
            path = inputs.archify-skills.outPath;
            subdir = ".";
            filter.maxDepth = 1;
          };

          local = {
            path = ./local;
            subdir = ".";
            filter.maxDepth = 1;
          };
        };

        # 所有 skill 逐一显式列出，按需注释/取消注释即可控制启停（注意 Antigravity 共享 20k token 描述预算）。
        skills.enable = [
          # --- local (2) ---
          "nix-remote-test-run"
          "nix-remote-test-setup"

          # --- archify (2) ---
          "archify"
          "archify-pr"

          # --- ponytail (7) ---
          "ponytail"
          "ponytail-audit"
          "ponytail-debt"
          "ponytail-gain"
          "ponytail-help"
          "ponytail-review"
          "ponytail-task-to-pr"

          # --- emacs-skills (13) ---
          "d2"
          "describe"
          "dired"
          "emacsclient"
          "github-activity"
          "gnuplot"
          "highlight"
          "mappu"
          "matplotlib"
          "mermaid"
          "open"
          "plantuml"
          "select"

          # --- mattpocock: engineering (20) ---
          # "ask-matt"
          "code-review"
          "codebase-design"
          "diagnosing-bugs"
          "domain-modeling"
          # "grill-with-docs"
          # "implement"
          # "implement-spec"
          # "improve-codebase-architecture"
          "pr"
          "prototype"
          "research"
          # "retro"
          # "setup-matt-pocock-skills"
          "tdd"
          # "to-spec"
          # "to-tickets"
          "triage"
          # "wayfinder"
          # "wizard"

          # --- mattpocock: productivity (7) ---
          # "grill-me"
          "grilling"
          # "handoff"
          # "teach"
          # "to-questionnaire"
          # "wait-what"
          "writing-for-agents"

          # --- mattpocock: in-progress (9) ---
          # "chief-of-staff"
          # "claude-handoff"
          # "loop-me"
          # "perfect-docs"
          # "setup-ts-deep-modules"
          # "software-factory"
          # "writing-beats"
          # "writing-fragments"
          # "writing-shape"

          # --- mattpocock: misc (4) ---
          # "git-guardrails-claude-code"
          # "migrate-to-shoehorn"
          # "scaffold-exercises"
          # "setup-pre-commit"

          # --- wondelai: code craftsmanship (8) ---
          # "clean-code"
          # "domain-driven-design"
          # "harness-audit"
          # "pragmatic-programmer"
          # "refactoring-patterns"
          # "software-design-philosophy"
          # "technical-documentation"
          # "working-with-legacy-code"

          # --- wondelai: systems architecture (5) ---
          # "clean-architecture"
          # "ddia-systems"
          # "high-perf-browser"
          # "release-it"
          # "system-design"

          # --- wondelai: UX & design (11) ---
          # "design-everyday-things"
          # "hooked-ux"
          # "improve-retention"
          # "ios-hig-design"
          # "lean-ux"
          # "microinteractions"
          # "refactoring-ui"
          # "steve-jobs-design-review"
          # "top-design"
          # "ux-heuristics"
          # "web-typography"

          # --- wondelai: product & innovation (8) ---
          # "37signals-way"
          # "continuous-discovery"
          # "design-sprint"
          # "inspired-product"
          # "jobs-to-be-done"
          # "lean-analytics"
          # "lean-startup"
          # "mom-test"

          # --- wondelai: strategy & growth (7) ---
          # "blue-ocean-strategy"
          # "cold-start-problem"
          # "crossing-the-chasm"
          # "good-strategy-bad-strategy"
          # "monetizing-innovation"
          # "obviously-awesome"
          # "traction-eos"

          # --- wondelai: marketing, sales & influence (10) ---
          # "contagious"
          # "cro-methodology"
          # "hundred-million-offers"
          # "influence-psychology"
          # "made-to-stick"
          # "negotiation"
          # "one-page-marketing"
          # "predictable-revenue"
          # "scorecard-marketing"
          # "storybrand-messaging"

          # --- wondelai: team & management (3) ---
          #"drive-motivation"
          #"high-output-management"
          #"team-topologies"

          # --- wondelai: metaskills (14) ---
          #"architecture-optimization"
          #"conversion-optimization"
          #"create-app"
          #"create-business"
          #"create-website"
          #"design-code-architecture"
          #"grow-app"
          #"grow-business"
          #"grow-website"
          #"improve-app"
          #"improve-business"
          #"improve-code-quality"
          #"improve-website"
          #"remove-technical-debt"
        ];

        # 通用共享目录 $HOME/.agents/skills 默认开启；各 agent 专属 target（如 pi、antigravity）
        # 由对应的 modules/llm/<agent>.nix 模块自行启用。
        targets.agents.enable = true;
      };

    };
}
