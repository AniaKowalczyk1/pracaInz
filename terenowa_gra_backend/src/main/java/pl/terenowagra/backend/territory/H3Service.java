
package pl.terenowagra.backend.territory;

import com.uber.h3core.H3Core;
import org.springframework.stereotype.Service;

import java.io.IOException;
import java.util.*;

import com.uber.h3core.util.LatLng;

import java.util.List;

@Service
public class H3Service {

    private final H3Core h3;

    public H3Service() throws IOException {
        this.h3 = H3Core.newInstance();
    }

    public String wyznaczPole(
            double latitude,
            double longitude
    ) {
        return h3.latLngToCellAddress(
                latitude,
                longitude,
                10
        );
    }

    public List<List<Double>> pobierzGranicePola(String cellId) {
        return h3.cellToBoundary(cellId).stream()
                .map(punkt -> List.of(
                        punkt.lat,
                        punkt.lng
                ))
                .toList();
    }

    public List<Map<String, Object>> pobierzSiatke(
            double minLat,
            double minLng,
            double maxLat,
            double maxLng) {

        if (minLat >= maxLat || minLng >= maxLng) {
            throw new IllegalArgumentException(
                    "Nieprawidłowy obszar mapy."
            );
        }

        if (minLat < -90 || maxLat > 90
                || minLng < -180 || maxLng > 180) {
            throw new IllegalArgumentException(
                    "Współrzędne poza zakresem."
            );
        }

        // Zabezpieczenie przed generowaniem zbyt dużej siatki.
        if ((maxLat - minLat) * (maxLng - minLng) > 0.005) {
            throw new IllegalArgumentException(
                    "Przybliż mapę, aby wyświetlić siatkę."
            );
        }

        List<LatLng> obszar = List.of(
                new LatLng(minLat, minLng),
                new LatLng(maxLat, minLng),
                new LatLng(maxLat, maxLng),
                new LatLng(minLat, maxLng)
        );

        Set<String> komorki = new LinkedHashSet<>(
                h3.polygonToCellAddresses(
                        obszar,
                        new ArrayList<>(),
                        10
                )
        );


        // Zawsze dodaj komórkę, w której leży środek widoku,
        // aby siatka nie zniknęła przy bardzo dużym przybliżeniu.
        double srodekLat = (minLat + maxLat) / 2.0;
        double srodekLng = (minLng + maxLng) / 2.0;
        komorki.add(wyznaczPole(srodekLat, srodekLng));

        // Dodaje sąsiadów, aby siatka sięgała również do krawędzi widoku.
        Set<String> pelnaSiatka = new LinkedHashSet<>();

        for (String komorka : komorki) {
            pelnaSiatka.addAll(h3.gridDisk(komorka, 1));
        }

        List<Map<String, Object>> wynik = new ArrayList<>();

        for (String komorka : pelnaSiatka) {
            List<List<Double>> wierzcholki =
                    h3.cellToBoundary(komorka).stream()
                            .map(punkt -> List.of(punkt.lat, punkt.lng))
                            .toList();

            Map<String, Object> pole = new HashMap<>();
            pole.put("cellId", komorka);
            pole.put("vertices", wierzcholki);

            wynik.add(pole);
        }

        return wynik;
    }



}
