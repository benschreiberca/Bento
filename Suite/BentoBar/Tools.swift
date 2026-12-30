import Foundation

let utilityTools: [UtilityTool] = [
  UtilityTool(
    "bentobar_status",
    "Read controls and every shortcut group, including hidden groups and members, in order. Positions start at 1.",
    read: true),
  UtilityTool(
    "bentobar_apps",
    "List available application names and bundle IDs. Optional search by name or ID. Does not open applications.",
    ["search": "string"], read: true),
  UtilityTool(
    "bentobar_settings",
    "Set enabled, autoGroup (discover menu apps), divider (optional spacer), collapsed (only icons left of divider), delay (0 for manual, 1–120 seconds to hide again), or style (compact, names, icons, both).",
    [
      "enabled": "boolean", "autoGroup": "boolean", "divider": "boolean", "collapsed": "boolean", "delay": "integer",
      "style": "string",
    ]),
  UtilityTool(
    "bentobar_create_group",
    "Create an empty shortcut group with a unique name up to 24 characters. Returns groupID.",
    ["name": "string"], required: ["name"]),
  UtilityTool(
    "bentobar_edit_group",
    "Change a group’s name, visibility, layout (tiles or rows), widget (auto, apps, network, utilities), symbol (see symbols in status), or 1-based position including hidden groups.",
    [
      "groupID": "string", "name": "string", "visible": "boolean", "symbol": "string",
      "widget": "string", "layout": "string",
      "position": "integer",
    ], required: ["groupID"]),
  UtilityTool(
    "bentobar_delete_group", "Remove a group and its shortcuts. Installed apps are untouched.",
    ["groupID": "string"], required: ["groupID"]),
  UtilityTool(
    "bentobar_add_app",
    "Append an installed app shortcut by bundleID from bentobar_apps. Does not launch it.",
    ["groupID": "string", "bundleID": "string"], required: ["groupID", "bundleID"]),
  UtilityTool(
    "bentobar_edit_app",
    "Change shortcut pinning, visibility or 1-based position within a group, counting hidden shortcuts.",
    [
      "groupID": "string", "bundleID": "string", "visible": "boolean", "pinned": "boolean",
      "position": "integer",
    ],
    required: ["groupID", "bundleID"]),
  UtilityTool(
    "bentobar_remove_app", "Remove a shortcut from a group without changing the installed app.",
    ["groupID": "string", "bundleID": "string"], required: ["groupID", "bundleID"]),
]
