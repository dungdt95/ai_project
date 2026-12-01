import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/room.dart';
import '../../providers/app_state.dart';
import '../../utils/vietqr_utils.dart';
import '../../widgets/location_selector.dart';
import '../../widgets/room_card.dart';
import '../locations/location_form_screen.dart';
import 'room_detail_screen.dart';
import 'room_form_screen.dart';

class RoomsScreen extends StatefulWidget {
  const RoomsScreen({super.key});

  @override
  State<RoomsScreen> createState() => _RoomsScreenState();
}

class _RoomsScreenState extends State<RoomsScreen> {
  final TextEditingController _search = TextEditingController();
  String _query = '';
  String _filter = 'all'; // all / occupied / vacant / expiring

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  String _norm(String s) => removeVietnameseDiacritics(s).toLowerCase().trim();

  List<Room> _filtered(AppState app) {
    final q = _norm(_query);
    return app.rooms.where((room) {
      final tenant = app.tenantOf(room);
      if (_filter == 'occupied' && !room.isOccupied) return false;
      if (_filter == 'vacant' && room.isOccupied) return false;
      if (_filter == 'expiring' &&
          !(tenant != null && (tenant.isExpiring || tenant.isExpired))) {
        return false;
      }
      if (q.isEmpty) return true;
      return _norm(room.roomNumber).contains(q) ||
          _norm(tenant?.fullName ?? '').contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final rooms = _filtered(app);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Quản lý phòng'),
        actions: [
          LocationSelector(
            locations: app.locations,
            currentLocationId: app.currentLocationId,
            onChanged: (id) => context.read<AppState>().switchLocation(id),
            onAddNew: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => const LocationFormScreen(),
            )),
          ),
          IconButton(
            onPressed: () async {
              await Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => RoomFormScreen(
                  locationId: app.currentLocationId,
                ),
              ));
              if (context.mounted) await context.read<AppState>().reloadRooms();
            },
            icon: const Icon(Icons.add),
            tooltip: 'Thêm phòng',
          ),
        ],
      ),
      body: app.rooms.isEmpty
          ? const Center(child: Text('Chưa có phòng nào.'))
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                  child: TextField(
                    controller: _search,
                    decoration: InputDecoration(
                      hintText: 'Tìm số phòng hoặc tên khách',
                      prefixIcon: const Icon(Icons.search),
                      isDense: true,
                      suffixIcon: _query.isEmpty
                          ? null
                          : IconButton(
                              icon: const Icon(Icons.clear),
                              onPressed: () {
                                _search.clear();
                                setState(() => _query = '');
                              },
                            ),
                    ),
                    onChanged: (v) => setState(() => _query = v),
                  ),
                ),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  child: Row(
                    children: [
                      for (final c in const [
                        ('all', 'Tất cả'),
                        ('occupied', 'Đang thuê'),
                        ('vacant', 'Trống'),
                        ('expiring', 'Sắp hết HĐ'),
                      ])
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(c.$2),
                            selected: _filter == c.$1,
                            onSelected: (_) => setState(() => _filter = c.$1),
                          ),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: rooms.isEmpty
                      ? const Center(child: Text('Không tìm thấy phòng phù hợp.'))
                      : RefreshIndicator(
                          onRefresh: () =>
                              context.read<AppState>().reloadRooms(),
                          child: GridView.builder(
                            padding: const EdgeInsets.all(12),
                            gridDelegate:
                                const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 3,
                              crossAxisSpacing: 8,
                              mainAxisSpacing: 8,
                              childAspectRatio: 0.95,
                            ),
                            itemCount: rooms.length,
                            itemBuilder: (context, idx) {
                              final room = rooms[idx];
                              final tenant = app.tenantOf(room);
                              return RoomCard(
                                room: room,
                                tenant: tenant,
                                onTap: () async {
                                  await Navigator.of(context)
                                      .push(MaterialPageRoute(
                                    builder: (_) =>
                                        RoomDetailScreen(room: room),
                                  ));
                                  if (context.mounted) {
                                    await context
                                        .read<AppState>()
                                        .reloadRooms();
                                  }
                                },
                              );
                            },
                          ),
                        ),
                ),
              ],
            ),
    );
  }
}
