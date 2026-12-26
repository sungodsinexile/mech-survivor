@tool
class_name TrackMarker
extends Marker3D
## Markers snap to the nearest road cross-section when generated.
## On a circuit, "Start / finish" is both lines. An A to B race starts there and ends at "Finish".
@export_enum("Start / finish", "Checkpoint + reset", "Section start", "Section end", "Finish (A to B)") var kind := 1
