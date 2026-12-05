import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/models/model.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:get/get.dart';

class _PortForward {
  int localPort;
  String remoteHost;
  int remotePort;

  _PortForward.fromJson(List<dynamic> json)
      : localPort = json[0] as int,
        remoteHost = json[1] as String,
        remotePort = json[2] as int;
}

class PortForwardPage extends StatefulWidget {
  const PortForwardPage({
    Key? key,
    required this.id,
    required this.password,
    this.loginMethod = '',
    this.isSharedPassword,
    this.forceRelay,
    this.connToken,
  }) : super(key: key);

  final String id;
  final String? password;
  final String loginMethod;
  final bool? forceRelay;
  final bool? isSharedPassword;
  final String? connToken;

  @override
  State<PortForwardPage> createState() => _PortForwardPageState();
}

class _PortForwardPageState extends State<PortForwardPage> {
  final TextEditingController localPortController = TextEditingController();
  final TextEditingController remoteHostController = TextEditingController();
  final TextEditingController remotePortController = TextEditingController();
  final RxList<_PortForward> pfs = RxList.empty(growable: true);
  late FFI _ffi;

  @override
  void initState() {
    super.initState();
    _ffi = FFI(null);
    _ffi.start(
      widget.id,
      isPortForward: true,
      password: widget.password,
      loginMethod: widget.loginMethod,
      isSharedPassword: widget.isSharedPassword,
      forceRelay: widget.forceRelay,
      connToken: widget.connToken,
      isRdp: false,
    );
    Get.put<FFI>(_ffi, tag: 'pf_${widget.id}');
    refreshTunnelConfig();
  }

  @override
  void dispose() {
    _ffi.close();
    _ffi.dialogManager.dismissAll();
    Get.delete<FFI>(tag: 'pf_${widget.id}');
    localPortController.dispose();
    remoteHostController.dispose();
    remotePortController.dispose();
    super.dispose();
  }

  void refreshTunnelConfig() async {
    String peer = bind.mainGetPeerSync(id: widget.id);
    if (peer.isEmpty) return;
    Map<String, dynamic> config = jsonDecode(peer);
    List<dynamic> infos = (config['port_forwards'] as List?) ?? [];
    List<_PortForward> result = List.empty(growable: true);
    for (var e in infos) {
      result.add(_PortForward.fromJson(e));
    }
    pfs.value = result;
  }

  @override
  Widget build(BuildContext context) {
    final portInputFormatter = [
      FilteringTextInputFormatter.allow(RegExp(
          r'^([0-9]|[1-9]\d|[1-9]\d{2}|[1-9]\d{3}|[1-5]\d{4}|6[0-4]\d{3}|65[0-4]\d{2}|655[0-2]\d|6553[0-5])$'))
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text('${translate('TCP tunneling')} - ${widget.id}'),
      ),
      body: Column(
        children: [
          Obx(() => Offstage(
                offstage: pfs.isEmpty,
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  color: const Color(0xFF007F00),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        translate('Listening ...'),
                        style: const TextStyle(fontSize: 16, color: Colors.white),
                      ),
                      Text(
                        translate('not_close_tcp_tip'),
                        style: const TextStyle(
                            fontSize: 11, color: Color(0xFFDDDDDD), height: 1.2),
                      ),
                    ],
                  ),
                ),
              )),
          Padding(
            padding: const EdgeInsets.all(12.0),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: localPortController,
                        keyboardType: TextInputType.number,
                        inputFormatters: portInputFormatter,
                        decoration: InputDecoration(
                          labelText: translate('Local Port'),
                          border: const OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: remoteHostController,
                        decoration: InputDecoration(
                          labelText: translate('Remote Host'),
                          hintText: 'localhost',
                          border: const OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: remotePortController,
                        keyboardType: TextInputType.number,
                        inputFormatters: portInputFormatter,
                        decoration: InputDecoration(
                          labelText: translate('Remote Port'),
                          border: const OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () async {
                      int? localPort = int.tryParse(localPortController.text);
                      int? remotePort = int.tryParse(remotePortController.text);
                      if (localPort != null &&
                          remotePort != null &&
                          (remoteHostController.text.isEmpty ||
                              remoteHostController.text.trim().isNotEmpty)) {
                        await bind.sessionAddPortForward(
                            sessionId: _ffi.sessionId,
                            localPort: localPort,
                            remoteHost: remoteHostController.text.trim().isEmpty
                                ? 'localhost'
                                : remoteHostController.text.trim(),
                            remotePort: remotePort);
                        localPortController.clear();
                        remoteHostController.clear();
                        remotePortController.clear();
                        refreshTunnelConfig();
                      }
                    },
                    child: Text(translate('Add')),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: Obx(() => ListView.separated(
                  itemCount: pfs.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final pf = pfs[index];
                    return ListTile(
                      title: Text(
                          '127.0.0.1:${pf.localPort} -> ${pf.remoteHost}:${pf.remotePort}'),
                      trailing: IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () async {
                          await bind.sessionRemovePortForward(
                              sessionId: _ffi.sessionId, localPort: pf.localPort);
                          refreshTunnelConfig();
                        },
                      ),
                    );
                  },
                )),
          ),
        ],
      ),
    );
  }
}
