#ifndef CSENSORS_H
#define CSENSORS_H

/// Liefert die Temperatur (°C) des heißesten Sensors oder -1, wenn keiner lesbar ist.
/// `name` erhält (falls nicht NULL) den Namen dieses Sensors.
double nocturne_max_temperature(char *name, int name_len);

#endif
