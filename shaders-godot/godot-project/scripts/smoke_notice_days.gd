extends SceneTree

# BEAUTY_2000 1759 — notifications group by day; a row shows a thumbnail only
# when the note carries a picture.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_notice_days")
	var now: int = 1_700_000_000
	t.check(NotificationsPanel.day_key(now) != NotificationsPanel.day_key(now - 86400),
		"a day apart is a different group")
	t.equals(NotificationsPanel.day_heading_text(now, now), "Today", "the current day is today")
	t.equals(NotificationsPanel.day_heading_text(now - 86400, now), "Yesterday", "the previous day is yesterday")
	var p := NotificationsPanel.new()
	root.add_child(p)
	await process_frame
	p.refresh([
		{"kind": "care", "severity": "info", "title": "Fed", "body": "now", "ts": now},
		{"kind": "care", "severity": "info", "title": "Then", "body": "old", "ts": now - 86400 * 2},
	])
	await process_frame
	var headings := 0
	for lab in p.find_children("*", "Label", true, false):
		if lab.has_meta("day_heading"):
			headings += 1
	var thumbs := p.find_children("NoteThumb*", "", true, false).size()
	t.check(headings == 2, "two days get two headings")
	t.check(thumbs == 0, "a note without a picture gets no stand-in tile")
	p.free()
	quit(t.finish())
