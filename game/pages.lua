-- The only ways out of the game: what Apple and the licenses ask for, three pages on the web that open in the browser. Nothing is sent along, and the
-- game itself never uses a network.

local Pages = {}

local SITE = "https://hmatt1.github.io/chromatic-flow-support/"
Pages.LIST = {
    { id = "page_privacy",  name = "Privacy",  url = SITE .. "privacy.html" },
    { id = "page_support",  name = "Support",  url = SITE },
    { id = "page_licenses", name = "Licenses", url = SITE .. "licenses.html" },          -- also in assets/licenses.txt
}

-- Returns whether there was something to open
function Pages.open(id)
    for _, page in ipairs(Pages.LIST) do
        if page.id == id then
            local ok, done = pcall(function() return love.system.openURL(page.url) end)
            return ok and done ~= false
        end
    end
    return false
end

return Pages