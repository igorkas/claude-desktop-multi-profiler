# Claude Desktop Multi-Profiler

Run several Claude Desktop accounts side by side on one Mac, for example Personal and Work. Each one gets its own name, icon style and Dock icon.

![Personal, Work and Side Project profiles side by side in the Dock](screenshots/dock.png)

![Step 1 of 4: three wizards ask how many profiles you want](screenshots/step-1.png)

![All seven icon styles side by side](screenshots/icon-styles.png)

## How to run it

Download the zip from [Releases](https://github.com/igorkas/claude-desktop-multi-profiler/releases/latest) and unzip it.

Open Terminal, type `bash ` (with a space), drag `Claude Desktop Multi-Profiler.command` into the window, and press Return.

You can also double-click the file. If you downloaded it, macOS may block it the first time. In that case go to System Settings → Privacy & Security, click **Open Anyway**, then double-click it again.

![System Settings, Privacy & Security, with the Open Anyway button highlighted](screenshots/privacy-security-open-anyway.jpg)

*The screenshot shows the script's earlier name. Yours will say "Claude Desktop Multi-Profiler.command".*

If double-clicking says you "do not have appropriate access privileges", the file lost its run permission while it was being copied. Use the Terminal method above, or run `chmod +x` followed by a space, drag the file in, press Return, and double-click it again. Sending the `.zip` instead of the bare file avoids this.

The script asks a few questions, makes the apps in `~/Applications/Claude Profiles`, and opens that folder so you can drag them to your Dock. Press Esc at any question to go back to the one before.

![Picking a color for the Work profile, with the wizards at the top](screenshots/pick-a-color.png)

![Fireworks when the Personal and Work profiles are ready](screenshots/all-set.png)

## What it does

Each profile is a tiny app, a few kilobytes, that opens your installed Claude with its own data folder. Logins, chats and settings live in that folder:

| Profile | Data folder |
|---|---|
| Your first profile | `~/Library/Application Support/Claude` (your existing Claude data) |
| Each other profile | `~/Library/Application Support/Claude-<Name>`, or a folder you pick |

It doesn't copy, change or re-sign Claude. Claude keeps updating itself as normal, and every profile uses the updated version.

## Icon styles

Each profile picks how its Dock icon stands out, in any color:

![All seven icon styles side by side](screenshots/icon-styles.png)

| Style | What it looks like |
|---|---|
| Outline | A colored ring around Claude's icon |
| Dot | A colored dot in the corner of Claude's icon |
| Ribbon | A ribbon around the bottom of Claude's icon with the profile's name |
| Corner | A colored tile with the first letter in the corner, with a white border |
| Recolor | Claude's icon repainted in your color |
| Letter | A plain colored square with the profile's first letter |
| Unchanged | Claude's own icon |

Icons are made on your Mac from your own copy of Claude. No icon files ship with this script.

## Good to know

- **Signing in:** sign in to each new profile from a private browser window. Otherwise your browser hands Claude whichever account it's already logged into.
- **Updates:** when Claude updates, quit all profiles, then reopen them from their icons. After an update Claude reopens as your first profile, not the one you were using.
- **Changing things:** run the script again to add a profile or change a color. It replaces only the small apps, never the data folders.
- **Removing a profile:** delete its app from `~/Applications/Claude Profiles`. To delete its chats and login too, delete its data folder.

## License

[MIT](LICENSE). Free to use, change and share.

Not made by or affiliated with Anthropic. Claude is a trademark of Anthropic.
