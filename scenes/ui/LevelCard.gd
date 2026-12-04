extends Button

const Campaign = preload("res://scenes/game/levels/Campaign.gd")


func configure(index: int) -> void:
	var path: String = Campaign.LEVELS[index]
	var details: Dictionary = %Preview.set_level(path)
	var unlocked := CampaignProgress.is_unlocked(index)
	var stars := CampaignProgress.get_stars(path)
	disabled = not unlocked
	%Number.text = "%02d" % (index + 1)
	%LevelTitle.text = details.title
	%LockLabel.visible = not unlocked
	%BestScore.text = "Best %d" % CampaignProgress.get_best_score(path) if stars > 0 else "%d birds" % details.birds
	tooltip_text = details.title if unlocked else "Clear level %d to unlock" % index
	for star_index in range(3):
		%Stars.get_child(star_index).modulate = Color.WHITE if star_index < stars else Color(0.4, 0.36, 0.26, 0.22)
	%Preview.modulate.a = 1.0 if unlocked else 0.4
	%LevelTitle.modulate.a = 1.0 if unlocked else 0.55
	%BestScore.modulate.a = 1.0 if unlocked else 0.55
	%Number.modulate.a = 1.0 if unlocked else 0.55
