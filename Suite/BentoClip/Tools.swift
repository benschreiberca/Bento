import Foundation

let utilityTools: [UtilityTool] = [
  UtilityTool(
    "bentoclip_status",
    "Check recording, pasteboard access, display limit and timeout. Never returns clipboard contents.",
    read: true),
  UtilityTool("bentoclip_pause", "Pause capture until the user resumes it in BentoClip."),
  UtilityTool(
    "bentoclip_settings", "Set clips per page (10, 25, 50, 100 or 200). Saved clips never expire.",
    ["limit": "integer"], required: ["limit"]),
]
