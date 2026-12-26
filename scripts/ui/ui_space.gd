class_name UiSpace
## The one spacing and corner scale for menus, dialogs and panels, in canvas px. Take every gap, padding and
## corner radius from here, so all screens look alike; tests in test_menus.gd reject raw numbers.

const TIGHT := 4  # inside one item: two lines of text, an icon and its number
const S := 8  # a label and its control; buttons or chips side by side
const M := 12  # between rows, fields and blocks
const MID := 16  # in a building panel: between its sections, and between the rows of one
const L := 20  # inside a panel's or dialog's edge; between columns and sections
const WIDE := 24  # in a building panel: above and below what a section holds
const XL := 40  # the side padding of a wide overview, like the help screen
const XXL := 80  # between the columns of a wide overview
const RADIUS_PANEL := 20  # corner of a panel, card or dialog
const RADIUS_HUD := 12  # corner of a small always-on HUD box or pill
const RADIUS_CONTROL := 8  # corner of a button, row, input or key cap
const CONTROL_H := 36.0  # height of a dropdown, slider row, switch row or plain button
