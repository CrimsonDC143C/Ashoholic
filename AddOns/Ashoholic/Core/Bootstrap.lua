local addonName = ...
local addon = _G[addonName] or {}
_G[addonName] = addon

-- All addon files share this single global table. Keep subsystem APIs grouped
-- under Data, Collectors, Integrations, Sync and UI; root-level entries are
-- reserved for app-wide entry points and explicitly retained compatibility names.
addon.name = addon.name or addonName
