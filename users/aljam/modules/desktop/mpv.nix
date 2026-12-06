{
  xdg.configFile."mpv/scripts/radio-cover-art.lua".source =
    pkgs.writeText "radio-cover-art.lua" ''
      local mp = require "mp"
      local msg = require "mp.msg"

      local timer = nil
      local current_artwork = nil

      local function radio_info()
        -- mpv resolves M3U entries before playback, so this is the Icecast URL,
        -- not the local .m3u playlist path.
        local path = mp.get_property("stream-open-filename") or ""
        local origin, mount = path:match("^(https?://[^/]+)(/.+)$")
        if not origin then
          return nil
        end

        mount = mount:match("^([^?]+)")
        local prefix = ""
        if mount ~= "/stream" then
          prefix = mount
        end

        return origin, prefix
      end

      local function http_get(url)
        local process = mp.command_native({
          name = "subprocess",
          args = {
            "curl",
            "--fail",
            "--silent",
            "--show-error",
            "--max-time",
            "5",
            url,
          },
          capture_stdout = true,
          capture_stderr = true,
        })

        if process and process.status == 0 then
          return process.stdout
        end

        return nil
      end

      local function download(url, output)
        local process = mp.command_native({
          name = "subprocess",
          args = {
            "curl",
            "--fail",
            "--silent",
            "--show-error",
            "--create-dirs",
            "--max-time",
            "10",
            url,
            "-o",
            output,
          },
          capture_stdout = true,
          capture_stderr = true,
        })

        return process ~= nil and process.status == 0
      end

      local function remove_cover()
        local tracks = mp.get_property_native("track-list") or {}

        for _, track in ipairs(tracks) do
          if track.type == "video" and track.title == "Radio Cover" then
            mp.commandv("video-remove", track.id)
          end
        end
      end

      local function set_cover(path)
        remove_cover()
        mp.commandv("video-add", path, "auto", "Radio Cover")
      end

      local function update()
        local info = radio_info()
        if not info then
          return
        end

        local origin, prefix = info
        local metadata_url = origin .. prefix .. "/now-playing.json"
        local metadata = http_get(metadata_url)
        if not metadata then
          return
        end

        local artwork = metadata:match('"artwork"%s*:%s*"([^"]+)"')
        if not artwork or artwork == "" or artwork == current_artwork then
          return
        end

        current_artwork = artwork
        local cache_path = os.getenv("HOME") .. "/.cache/mpv/radio-cover.jpg"

        if download(artwork, cache_path) then
          set_cover(cache_path)
        else
          msg.warn("Could not download radio cover art")
        end
      end

      local function stop_timer()
        if timer then
          timer:kill()
          timer = nil
        end
      end

      local function start_timer()
        stop_timer()
        update()
        timer = mp.add_periodic_timer(5, update)
      end

      mp.register_event("file-loaded", function()
        current_artwork = nil

        if radio_info() then
          start_timer()
        else
          stop_timer()
        end
      end)

      mp.register_event("end-file", stop_timer)
    '';
}