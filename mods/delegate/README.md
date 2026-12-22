# delegate

A Claude Code mod that writes the order for another agent (Codex, Copilot or any other) with what this conversation already knows, so you do not explain everything again. It works in the desktop app and the terminal.

Install it with float-ai: pick **delegate** in the **Plugins and mods** step of `float-ai setup`, or run `float-ai install` to install everything the repository lists. Restart Claude Code afterwards.

- **⇢ Delegate…** sits in the row right above the prompt box and opens a pane. Write the task in one sentence, choose whether the other agent may change files or only look and answer, and press **Write the order**.
- Correct the order in the same pane, then press **Copy** and paste it in the other agent.
- `/delegate <the task>` does the same from the prompt. Where no pane can be drawn, it answers with the order.

What the order holds: the goal, what is already known, where to look, the limits and how to check that it is done, in the language of your task. It takes only what the conversation says, and is told to leave out passwords, keys and tokens. Read it before you paste it: it leaves this conversation when you do.

It speaks Spanish or English: the language chosen in Claude Code (`language` in its settings) when there is one, else the one of float-ai's menus.

It does not run the other agent or send it anything: copying is yours.

Cost: each order is one model call on your Claude usage. It runs on the current conversation at low effort, reusing its prompt cache. Before the first reply of a session, or while Claude is working, it uses Haiku on the task alone. Nothing runs until you ask for an order.
