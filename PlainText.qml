import QtQuick
import qs.Commons
import qs.Commons as Commons

// Plain-text wrapper enforcing Text.PlainText on every text element in the plugin
// so untrusted PipeWire node names or scene labels can never be parsed as markup.
Text {
  textFormat: Text.PlainText
  font.family: Style.font.family
  font.pixelSize: Style.font.body
  color: Commons.Color.popups.text
  elide: Text.ElideRight
}
