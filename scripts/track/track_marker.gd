@tool
class_name TrackMarker
extends Marker3D
## Markers snap to the nearest road cross-section when generated.
@export_enum("Start / finish", "Checkpoint + reset", "Section start", "Section end") var kind := 1
