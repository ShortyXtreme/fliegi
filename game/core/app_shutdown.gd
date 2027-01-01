class_name AppShutdown
extends RefCounted
## M3.16 (Durchsicht S13): Statische Objekt-Referenzen vor dem Beenden freigeben.
##
## Ursache des Abbruchs nach den Duell-Tests (Exit 134, „double free or corruption“ bzw.
## „corrupted size vs. prev_size“): Ein GDScript-Lambda ist mit einem Signal eines Objekts
## verbunden, das nur noch in einer statischen Variable hängt (z. B. CombatEvents._bus). Godot
## räumt statische Variablen erst nach den Skripten auf; das Trennen der Verbindung beim
## Freigeben des Busses greift dann auf schon freigegebene Lambda-/Skriptdaten zu. Kleinster
## Nachbau: ein Lambda an CombatEvents.bus().shot_fired hängen und beenden (Exit 134).
##
## Abhilfe: Vor jedem quit() (Testläufer, Selbsttest, Menü „Beenden“, Fenster schließen) diese
## Referenzen leeren, solange alle Skripte noch leben. Caches mit reinen Ressourcen bleiben.

static var released := 0


static func release_statics() -> void:
	released += 1
	CombatEvents._bus = null
	GroundEvents._bus = null
	EconomyEvents._bus = null          # M4 (Paket 0a)
	SimClock.current = null
	GroundTargetRegistry.current = null
	OrdnanceSystem.current = null
	Economy.current = null
	ConvoyService.current = null
	BuildService.current = null
	MatchDirector.current = null
	IntelService.current = null
	RoleService.current = null
	RequestBus.current = null
	RadioReports.current = null
	# M4.2 (Notbehelf §11 Nr. 6 aufgelöst): auch die übrigen M4-Dienste und der Staffelplaner-Index
	MatchSetup.current = null
	StructureVisuals.current = null
	RoleDesk.current = null
	GroundFires.current = null
	OrdnancePlanner.current = null
	Council.current = null          # Gefechtsstand (Lagebesprechung, Aufklärung steckt, Laufzettel)
	ReconPins.current = null
	Laufzettel.current = null
	HallProps._mats.clear()
	VegetationMeshes.release_statics()
	AirfieldDressing._hedge_mesh = null
	GraphicsQuality._waters.clear()
	SquadronPlanner._by_nation.clear()
	MapRelief.reset()
	GroundCrewBrain.player_probe = Callable()
	GroundCrewBrain.all.clear()
	GroundCrewDispatch._live.clear()
	GroundNav.movers.clear()
	GroundNav.walkers.clear()
	GroundNav._statics.clear()
	AirfieldPhases._fleet.clear()
	Interactable._all.clear()
	Spotting.radars.clear()
	ProjectileSystem.current = null
	ProjectileSystem._targets.clear()
	HitValidator.current = null
	TreeObstacles.current = null
	SeatService.current = null
	JobBoard.current = null
	SoundDirector.instance = null
	Feedback.instance = null
	FeedbackLog.instance = null


## M4.1 (Feedback M4.0 H4): Beim Zurückkehren ins Hauptmenü (alte Spielszene ist schon freigegeben)
## alle spielbezogenen Statics leeren, damit die nächste Partie sauber startet: Busse (mit Lambda-
## Verbindungen der alten Szene), Dienste (*.current), Listen von Personal, Wagen, Hindernissen.
## Bleiben: Feedback/FeedbackLog (hängen an der Wurzel und leben weiter), Einstellungen, Caches.
static var sessions_reset := 0


static func reset_session() -> void:
	sessions_reset += 1
	var fb = Feedback.instance
	var fl = FeedbackLog.instance
	release_statics()
	released -= 1
	Feedback.instance = fb if fb != null and is_instance_valid(fb) else null
	FeedbackLog.instance = fl if fl != null and is_instance_valid(fl) else null
	MatchSetup.zeitraffer = false
	MatchSetup.config_override = {}
	EntityIds.reset()                    # M4.11 S7 (Vertrag §15): Id-Räume für die nächste Partie
	Aircraft._next_entity_id = 1
	Game.menu_hook = Callable()


## Statische Referenzen freigeben und am Bildende beenden.
static func quit(tree: SceneTree, code := 0) -> void:
	if tree == null:
		return
	release_statics()
	tree.paused = false
	tree.quit.call_deferred(code)
