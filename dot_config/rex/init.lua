rex.set("resume.trust.jj_watch", {
  command = { "fish", "-c", "jj_watch $argv[2..]", "jj_watch" },
  flags = {
    ["--interval"] = { "keep", values = 1 },
    ["--revisions"] = { "keep", values = 1 },
  },
})
