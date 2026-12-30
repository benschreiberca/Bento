import Foundation

let utilityTools = [
  UtilityTool(
    "bento_status",
    "List the five utilities, installed versions, availability and running state. No clipboard or window contents.",
    read: true),
  UtilityTool(
    "bento_request_open",
    "Ask locally to open BentoClean, BentoSnap, BentoClip, BentoBar or BentoPower by name. Each has separate permissions.",
    ["app": "string"], required: ["app"]),
]
