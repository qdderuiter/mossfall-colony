class_name UiSpace
## The one spacing scale for menus, dialogs and panels, in canvas px. Take every gap and padding from here, so all
## screens breathe alike; a test in test_menus.gd rejects raw numbers.

const TIGHT := 4  # inside one item: two lines of text, an icon and its number
const S := 8  # a label and its control; buttons or chips side by side
const M := 16  # between rows, fields and blocks
const L := 24  # inside a panel's or dialog's edge; between columns and sections
const CONTROL_H := 36.0  # height of a dropdown, slider row, switch row or plain button
