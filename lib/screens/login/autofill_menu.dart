import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const _channel = MethodChannel('marchkov/autofill');

Widget loginContextMenu(BuildContext context, EditableTextState field) {
  final buttons = field.contextMenuButtonItems;
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    buttons.insert(
        0,
        ContextMenuButtonItem(
          label: '自动填充',
          onPressed: () => _requestAutofill(field),
        ));
  }
  return AdaptiveTextSelectionToolbar.buttonItems(
    anchors: field.contextMenuAnchors,
    buttonItems: buttons,
  );
}

Future<void> _requestAutofill(EditableTextState field) async {
  field.hideToolbar();
  final box = field.renderEditable;
  final scale = View.of(field.context).devicePixelRatio;
  final rect = box.localToGlobal(Offset.zero) & box.size;
  var message = '请在 Android 8.0 或更高版本的系统设置中启用自动填充服务';
  try {
    final requested = await _channel.invokeMethod<bool>('request', {
      'id': field.autofillId,
      'bounds': [rect.left, rect.top, rect.right, rect.bottom]
          .map((v) => (v * scale).round())
          .toList(),
    });
    if (requested == true) return;
  } on PlatformException {
    message = '无法调起系统自动填充服务';
  } on MissingPluginException {
    message = '此版本不支持手动请求填充';
  }
  if (field.mounted) {
    ScaffoldMessenger.of(field.context)
        .showSnackBar(SnackBar(content: Text(message)));
  }
}
