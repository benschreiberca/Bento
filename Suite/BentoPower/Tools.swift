import Foundation

let utilityTools = [
  UtilityTool(
    "bentopower_status",
    "Read current battery, AC, thermal and idle sleep status. No hardware identifiers or history.",
    read: true),
  UtilityTool(
    "bentopower_profiles", "Read usage profiles and guidance. No changes to power settings.",
    read: true),
]
