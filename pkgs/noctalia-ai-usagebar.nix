{
  lib,
  stdenvNoCC,
  fetchFromGitHub,
  fetchurl,
}:
# The felipeartur/ai-usagebar Noctalia plugin with brand logos (LobeHub icons) in place of the
# Tabler provider glyphs. Renamed to diego/ai-usagebar so the community copy cannot replace it.
# It is a path source, so Noctalia never updates it: bump rev to follow upstream.
let
  icons = fetchurl {
    url = "https://registry.npmjs.org/@lobehub/icons-static-svg/-/icons-static-svg-1.107.0.tgz";
    hash = "sha256-w/bdgAFiHI5XbytxjLCizqXqmIEYsXuA1qn8le5KsiU=";
  };
  # brand = LobeHub mono file. Each uses fill="currentColor", which the plugin swaps for a palette color.
  logos = {
    anthropic = "claude";
    openai = "openai";
    openrouter = "openrouter";
    zai = "zai";
  };
in
stdenvNoCC.mkDerivation {
  pname = "noctalia-ai-usagebar";
  version = "3.0.0";

  src = fetchFromGitHub {
    owner = "noctalia-dev";
    repo = "community-plugins";
    rev = "2aa247e8fcfee57e520048e02eca3e33dfebfe67";
    sparseCheckout = [ "ai-usagebar" ];
    hash = "sha256-v/CK9B4QdIR3RNk9YgLglFPtfVYCpoxahnD74bSUXjA=";
  };
  sourceRoot = "source/ai-usagebar";

  # ui.image takes no tint. So each logo is written to the data dir once per palette color, with
  # the hex in the file name: a theme change gives a new path and the texture cache reloads it.
  postPatch = ''
    substituteInPlace plugin.toml \
      --replace-fail 'id = "felipeartur/ai-usagebar"' 'id = "diego/ai-usagebar"' \
      --replace-fail 'plugin_api = 43' 'plugin_api = 55' \
      --replace-fail '{ value = "named", label_key = "settings.visualization.option.named" },' \
        '{ value = "named", label_key = "settings.visualization.option.named" },
      { value = "ring", label_key = "settings.visualization.option.gauge" },'
    # The scripts open their own panel by full id.
    sed -i 's|felipeartur/ai-usagebar:|diego/ai-usagebar:|g' *.luau

    substituteInPlace shared.luau --replace-fail \
      'function M.providerDashboard(id)' \
      'local PROVIDER_LOGOS = { ${lib.concatMapStringsSep ", " (b: "${b} = true") (builtins.attrNames logos)} }
    local LOGO_WRITTEN = {}

    function M.providerLogo(id, brand, role)
        local key = type(brand) == "string" and brand or M.baseProvider(id)
        if key == "anthropic_api" then key = "anthropic" end
        if not PROVIDER_LOGOS[key] then return nil end
        local hex, dir = noctalia.getColor(role or "on_surface"), noctalia.pluginDataDir()
        if hex == nil or dir == nil then return nil end
        local path = dir .. "/logo-" .. key .. "-" .. hex:sub(2) .. ".svg"
        if not LOGO_WRITTEN[path] and not noctalia.fileExists(path) then
            local svg = noctalia.readFile(noctalia.pluginDir() .. "/logos/" .. key .. ".svg")
            if svg == nil or not noctalia.writeFile(path, (svg:gsub("currentColor", hex))) then return nil end
        end
        LOGO_WRITTEN[path] = true
        return path
    end

    function M.providerDashboard(id)'

    # The logo takes the role the glyph had: on_surface, or secondary/error for stale and failed chips.
    # update() polls the palette every 2 s and redraws on a change, keeping the upstream 30 s refresh.
    substituteInPlace bar.luau \
      --replace-fail 'local function hideExhaustedValue(metric)' \
        'local function providerMark(entry, color, fallback)
        local logo = shared.providerLogo(entry.id, entry.brand, color)
        if logo then return ui.image({ path = logo, width = 16, height = 16, fit = "contain" }) end
        return readingGlyph(fallback or providerGlyph(entry.id, entry.brand), color)
    end

    local function hideExhaustedValue(metric)' \
      --replace-fail 'readingGlyph(providerGlyph(entry.id, entry.brand), identityColor) or nil' \
        'providerMark(entry, identityColor) or nil' \
      --replace-fail 'readingGlyph(item.glyph or providerGlyph(entry.id, entry.brand),' \
        'providerMark(entry, identityColor, item.glyph) or readingGlyph(item.glyph,' \
      --replace-fail 'noctalia.setUpdateInterval(30000)' 'noctalia.setUpdateInterval(2000)' \
      --replace-fail '        if glyph ~= nil then vertNodes[#vertNodes + 1] = glyph end' \
        '        -- ring (vertical bar only): a gauge around the logo in place of the percentage text.
            -- Sizes are before the bar scale (1.5 here): 22 px is the widest ring that clears the capsule.
            -- No stacking container exists: the 13 px mark is laid out under the ring, then painted 17.5 px up into its centre.
            local ring = percent ~= nil and visualization == "ring" and not hasSubmodels
            if ring then
                local logo = shared.providerLogo(entry.id, entry.brand, identityColor)
                local mark = logo and ui.image({ path = logo, width = 13, height = 13, fit = "contain" })
                    or ui.glyph({ name = providerGlyph(entry.id, entry.brand), size = 13, color = identityColor })
                vertNodes[#vertNodes + 1] = ui.column({ width = 22, height = 22, align = "center" }, {
                    ui.ring({ progress = math.max(0, math.min(100, percent)) / 100,
                        fill = fill, track = "on_surface/0.16", thickness = 2, width = 22, height = 22 }),
                    ui.column({ translateY = -17.5, align = "center" }, { mark }),
                })
            elseif glyph ~= nil then
                vertNodes[#vertNodes + 1] = glyph
            end' \
      --replace-fail '        local reading = hasSubmodels and valueNode or withCountdown(valueNode, metric, true)' \
        '        local reading = hasSubmodels and valueNode or withCountdown(not ring and valueNode or nil, metric, true)' \
      --replace-fail 'function update()
        render()
    end' \
        'local lastInk, ticks = nil, 0
    function update()
        ticks = ticks + 1
        local ink = noctalia.getColor("on_surface")
        if ink ~= lastInk or ticks >= 15 then
            lastInk, ticks = ink, 0
            render()
        end
    end'
  '';

  installPhase = ''
    runHook preInstall
    d=$out/ai-usagebar
    mkdir -p $d/logos
    cp -r . $d
    tar xzf ${icons} -C "$TMPDIR"
    ${lib.concatStrings (
      lib.mapAttrsToList (brand: file: ''
        sed -e 's/width="1em"/width="64"/' -e 's/height="1em"/height="64"/' \
          "$TMPDIR/package/icons/${file}.svg" > $d/logos/${brand}.svg
      '') logos
    )}
    runHook postInstall
  '';

  meta = {
    description = "AI Usage Noctalia plugin with provider brand logos in palette colors";
    license = lib.licenses.mit;
  };
}
