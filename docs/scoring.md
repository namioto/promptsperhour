# How AI Intensity is scored

```
AI Intensity = PPH × (1 + 0.4 log₂ S)
```

- **PPH**: prompts you sent in the last 60 minutes, across all sessions
- **S**: average number of active sessions over the last 60 minutes, at least 1. A session is active while its agent is working, or for 10 minutes after you send it a prompt. The app samples the count once a minute.

The shape of the bonus comes from research on task switching. The weight 0.4 is a design choice, narrowed down with the checks below. This page separates the two so you can check each step.

## 1. Shape: from task-switching research

- Switching between tasks has a cost: you need time to reconfigure for the new task (Rubinstein, Meyer & Evans, 2001).
- A suspended goal fades from memory, so the longer you are away from a task, the longer it takes to resume (Altmann & Trafton, 2002; Monk, Trafton & Boehm-Davis, 2008).
- Supervising several autonomous agents has the same trade-off: time spent on one is time spent neglecting the others (Olsen & Wood, 2004).
- With S sessions, you leave each one alone roughly S times as long. Doubling S therefore adds a roughly constant resumption cost, which gives the `log₂ S` term.
- There is no cap. Working memory holds about four chunks for most people (Cowan, 2001), but some handle far more (Watson & Strayer, 2010, found a small group of "supertaskers" with no dual-task cost). Someone who keeps more sessions active at a high PPH should keep scoring higher. If you open more sessions than you can handle, your PPH drops, and so does the score, because the bonus multiplies PPH.

## 2. Plausible range: from switching cost

The weight is the extra effort per doubling of S, relative to the effort of one prompt:

```
w ≈ resumption cost per doubling ÷ your time per prompt
```

- Resumption lags in lab tasks are a few seconds. Re-reading an agent's output and recalling what that session was doing plausibly takes 10–20 seconds (assumption).
- Your own time per prompt (reading the result, deciding, typing) plausibly takes 20–60 seconds (assumption). This is not the gap between prompts, which also includes time spent waiting for the agent.

That puts w roughly between **0.2 and 1**. Both inputs are estimates, so this only sets bounds.

## 3. Robustness: the bonus must not outweigh real prompting

Two checks compare a multi-session user against one focused session at PPH 60.

**A. No reversal.** Four sessions kept active with one short prompt every 10 minutes each (PPH 24, S = 4) must not beat the focused session:

```
24 × (1 + 2w) < 60   →   w < 0.75
```

**B. At least half the prompting.** With four active sessions, matching the focused session should take more than half its prompts:

```
60 ÷ (1 + 2w) > 30   →   w < 0.5
```

Prompts alone cannot raise S cheaply: each prompt keeps one session active for 10 minutes, so input-driven S is at most PPH ÷ 6.

## 4. Observation: active time is short

A session drops out of the active count 10 minutes after your last prompt, or as soon as its agent finishes. In the author's own usage, the 60-minute average rarely reaches 4, even on heavy days. Holding S near 4 while keeping PPH high is hard, and at w = 0.4 it earns 1.8×.

## Choice

The checks leave **0.2 ≤ w < 0.5**. 0.4 is the round value near the top of that range: it rewards running several sessions as much as the checks allow.

| Active sessions S | Multiplier | At PPH 60 |
|---:|---:|---:|
| 1 | 1.0 | 60 |
| 2 | 1.4 | 84 |
| 4 | 1.8 | 108 |
| 8 | 2.2 | 132 |

## What is derived and what is chosen

| Derived from research or arithmetic | Chosen |
|---|---|
| Log shape, no cap | Re-orientation time 10–20 s and time per prompt 20–60 s |
| Range 0.2–1 from those estimates | "Half the prompting" and "four sessions" in check B |
| Upper bounds from checks A and B | 0.4 within the remaining range |

## Known limitations

- Both time estimates in step 2 are assumptions, not measurements of Claude Code users.
- The observation in step 4 comes from one person's usage.
- Automated work (scheduled `/loop` tasks, for example) keeps a session busy without prompts, so it raises S for free. This is intentional: those sessions still need your attention. Three always-busy automated sessions next to one focused session give 1.8×.
- The weight lives in `MetricsConfig.sessionWeight` and can be changed.

## References

- Rubinstein, J. S., Meyer, D. E., & Evans, J. E. (2001). Executive control of cognitive processes in task switching. *Journal of Experimental Psychology: Human Perception and Performance*, 27(4), 763–797.
- Altmann, E. M., & Trafton, J. G. (2002). Memory for goals: An activation-based model. *Cognitive Science*, 26(1), 39–83.
- Monk, C. A., Trafton, J. G., & Boehm-Davis, D. A. (2008). The effect of interruption duration and demand on resuming suspended goals. *Journal of Experimental Psychology: Applied*, 14(4), 299–313.
- Cowan, N. (2001). The magical number 4 in short-term memory: A reconsideration of mental storage capacity. *Behavioral and Brain Sciences*, 24(1), 87–114.
- Watson, J. M., & Strayer, D. L. (2010). Supertaskers: Profiles in extraordinary multitasking ability. *Psychonomic Bulletin & Review*, 17(4), 479–485.
- Olsen, D. R., & Wood, S. B. (2004). Fan-out: Measuring human control of multiple robots. *Proceedings of CHI 2004*, 231–238.
