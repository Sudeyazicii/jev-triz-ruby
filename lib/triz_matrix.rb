# frozen_string_literal: true

module Yenilik
  class TrizMatrix
    # Altshuller TRIZ ilkelerinin Yazılım Mühendisliği alanına uyarlanmış modelleri
    FAIL_CLOSED_OPTION = {
      key: 'other_none',
      label: 'Hiçbiri / Belirsiz (Other / None - Fail Closed)',
      description: 'Mevcut seçenekler sorunu tam açıklamıyor veya model güven eşiği altında.'
    }.freeze

    PROBLEMS = [
      {
        key: 'latency',
        label: 'Yüksek Yanıt Süresi / Gecikme (Latency & Throughput)',
        description: 'Sistem istekleri yavaş karşılıyor, yanıt süreleri kabul edilemez düzeyde.'
      },
      {
        key: 'code_review',
        label: 'Kod İnceleme & Teknik Borç Darboğazı (Review & Tech Debt)',
        description: 'AI veya ekip çok hızlı kod üretiyor ancak PR incelemeleri ve kalite güvence tıkanıyor.'
      },
      {
        key: 'memory_bloat',
        label: 'Aşırı Bellek & Kaynak Tüketimi (Memory & Resource Bloat)',
        description: 'Uygulama yüksek RAM/CPU harcıyor, dikey ve yatay ölçekleme maliyetleri uçuyor.'
      },
      {
        key: 'distributed_consistency',
        label: 'Dağıtık Sistem Tutarsızlığı & Ağ Kırılganlığı (Consistency & Failure)',
        description: 'Mikroservisler arası veri tutarsızlığı, senkron RPC gecikmeleri veya ağ hataları.'
      },
      {
        key: 'cognitive_load',
        label: 'Geliştirici Bilişsel Yükü & Mimari Karmaşıklık (Complexity & Fatigue)',
        description: 'Kod tabanı aşırı karmaşık, yeni özellik eklemek haftalar sürüyor, soyutlama kaosu var.'
      }
    ].freeze

    CONTRADICTIONS = {
      'latency' => [
        { key: 'memory_cost', label: 'Bellek ve Kaynak Tüketimi Artar (Önbellek şişer)' },
        { key: 'consistency_risk', label: 'Veri Tutarsızlığı Riski Doğar (Eventual consistency)' },
        { key: 'architecture_complexity', label: 'Asenkron / Dağıtık Mantık Mimari Karmaşıklığı Artırır' },
        { key: 'network_overhead', label: 'Ağ Üzerinde Replikasyon Yükü Artar' },
        { key: 'staleness', label: 'Kullanıcıya Bayat Veri Gösterilme İhtimali Artar' }
      ],
      'code_review' => [
        { key: 'delivery_delay', label: 'Teslimat Hızı ve Sürüm Frekansı Düşer' },
        { key: 'developer_friction', label: 'Geliştirici Motivasyonu ve Süreç Bürokrasisi Bozulur' },
        { key: 'ci_cost', label: 'CI/CD Pipeline Süreleri ve Bulut Test Maliyetleri Patlar' },
        { key: 'context_loss', label: 'İncelemecilerde Dikkat Dağınıklığı ve Yüzeysel Onaylar Başlar' },
        { key: 'merge_conflict', label: 'Uzun Bekleyen Branchlerde Çakışma Sayısı Katlanır' }
      ],
      'memory_bloat' => [
        { key: 'cpu_latency', label: 'CPU Yükü ve Hesaplama Süresi Artar (GC veya yeniden hesaplama)' },
        { key: 'throughput_drop', label: 'Saniyelik İstek Kapasitesi (RPS) Sınırlandırılır' },
        { key: 'code_readability', label: 'Düşük Seviyeli Optimizasyonlar Kod Okunurluğunu Bozar' },
        { key: 'cold_start', label: 'İsteğe Bağlı Yüklemede (Lazy Loading) Soğuk Başlangıç Gecikmesi Doğar' },
        { key: 'cache_miss_penalty', label: 'Önbellek Boşaltıldığında Veritabanı Darboğazı Oluşur' }
      ],
      'distributed_consistency' => [
        { key: 'availability_drop', label: 'Sistem Erişilebilirliği (Availability) Düşer (CAP Teoremi)' },
        { key: 'latency_spike', label: 'Dağıtık Kilitler ve İki Aşamalı Taahhüt (2PC) Yanıt Süresini Katlar' },
        { key: 'deadlock_risk', label: 'Dağıtık Kilitlenmeler (Deadlock) ve Kuyruk Tıkanmaları Doğar' },
        { key: 'operational_burden', label: 'SRE / DevOps İzleme ve Kurtarma Operasyonu Ağırlaşır' },
        { key: 'rollback_complexity', label: 'Hata Durumunda Telafi Edici İşlemler (Saga) Karmaşıklaşır' }
      ],
      'cognitive_load' => [
        { key: 'rigidity', label: 'Aşırı Katı Kurallar ve Esneklik Kaybı' },
        { key: 'abstraction_leak', label: 'Sızdıran Soyutlamalar (Leaky Abstractions) Alt Hataları Gizler' },
        { key: 'runtime_overhead', label: 'Fazla Katman ve Yansıtma (Reflection) Performansı Düşürür' },
        { key: 'onboarding_ramp', label: 'Yeni Mühendislerin Sisteme Alışma Süresi Uzar' },
        { key: 'boilerplate_code', label: 'Şablon ve Yapılandırma Kodu İş Mantığının Önüne Geçer' }
      ]
    }.freeze

    SOLUTIONS = {
      'latency' => [
        {
          key: 'caching',
          label: 'Önbellekleme & Memoization (TRIZ: Ön Eylem / #10)',
          description: 'Sık istenen hesaplamaları belleğe alarak gecikmeyi mikrosaniyelere indirir.'
        },
        {
          key: 'async_queues',
          label: 'Asenkron Kuyruklar & Arka Plan İşleri (TRIZ: Aracılık / #24)',
          description: 'Ağır işleri arka plana devredip istemciye anında 202 Accepted döner.'
        },
        {
          key: 'parallelization',
          label: 'Paralelleştirme & İş Bölümleme (TRIZ: Bölümleme / #1)',
          description: 'Bağımsız sorguları veya iş parçalarını eşzamanlı çalıştırır.'
        },
        {
          key: 'read_replicas',
          label: 'Okuma Replikaları & CQRS (TRIZ: Kopyalama / #26)',
          description: 'Yazma ve okuma veri akışlarını fiziksel olarak ayırır.'
        },
        {
          key: 'dynamic_compression',
          label: 'Yük Azaltma & Veri Sıkıştırma (TRIZ: Dinamiklik / #15)',
          description: 'Payload boyutunu düşürerek ağ transfer gecikmesini minimize eder.'
        }
      ],
      'code_review' => [
        {
          key: 'tiered_verification',
          label: 'Kademeli Doğrulama & Otomatik Kapılar (TRIZ: Ön Eylem / #10)',
          description: 'Statik analiz, test ve linter kontrollerini PR öncesi otomatik filtreler.'
        },
        {
          key: 'micro_prs',
          label: 'Mikro PR & Küçük Atomik Dilimler (TRIZ: Bölümleme / #1)',
          description: 'Büyük değişiklikleri 200 satır altı atomik parçalara böler.'
        },
        {
          key: 'ai_review_assist',
          label: 'AI Ön-Eleme & Şablon Taraması (TRIZ: Başka Boyuta Geçiş / #17)',
          description: 'Standart güvenlik ve stil ihlallerini insan incelemeciden önce yapay zekaya emanet eder.'
        },
        {
          key: 'pair_programming',
          label: 'Eşli Programlama & Canlı İnceleme (TRIZ: Birleştirme / #5)',
          description: 'Asenkron PR bekleme süresini canlı kod yazımıyla ortadan kaldırır.'
        },
        {
          key: 'feature_flags',
          label: 'Özellik Bayrakları (Feature Flags) ile Ayırma (TRIZ: Zaman Ayırma / #19)',
          description: 'Kod dağıtımını (deployment) kullanıcıya açılıştan (release) bağımsızlaştırır.'
        }
      ],
      'memory_bloat' => [
        {
          key: 'streaming_processing',
          label: 'Akış Tabanlı İşleme & Tembel Değerlendirme (TRIZ: Süreklilik / #20)',
          description: 'Tüm veriyi belleğe yüklemek yerine satır satır Stream / Lazy işler.'
        },
        {
          key: 'object_pooling',
          label: 'Nesne Havuzlama & Geri Dönüşüm (TRIZ: Geri Dönüşüm / #34)',
          description: 'Sürekli yeni nesne tahsis edip GC tetiklemek yerine nesneleri tekrar kullanır.'
        },
        {
          key: 'offload_storage',
          label: 'Soğuk Veriyi Disk/Nesne Deposuna İtme (TRIZ: Yer Değiştirme / #2)',
          description: 'Nadir erişilen veriyi RAM yerine Redis/S3 katmanına boşaltır.'
        },
        {
          key: 'compact_data_structures',
          label: 'Kompakt Veri Yapıları & Bit Dizileri (TRIZ: Boyut Değişimi / #7)',
          description: 'JSON/Hash yerine protobuf, struct veya bitmask kullanarak bellek ayak izini küçültür.'
        },
        {
          key: 'ttl_eviction',
          label: 'Agresif TTL & LRU Tahliye Politikası (TRIZ: Atılabilirlik / #27)',
          description: 'Ömrünü tamamlayan nesneleri ve önbellek girdilerini proaktif temizler.'
        }
      ],
      'distributed_consistency' => [
        {
          key: 'saga_pattern',
          label: 'Saga Kalıbı & Telafi Edici İşlemler (TRIZ: Ters Eylem / #9)',
          description: 'Ağır 2PC kilitleri yerine asenkron adımlar ve geri alma (rollback) eylemleri kullanır.'
        },
        {
          key: 'eventual_consistency',
          label: 'Nihai Tutarlılık & Idempotent Olaylar (TRIZ: Zaman Ayırma / #19)',
          description: 'Anlık mutlak tutarlılık yerine sistemin zaman içinde dengelenmesini sağlar.'
        },
        {
          key: 'outbox_pattern',
          label: 'İşlem Kutusu (Transactional Outbox) Kalıbı (TRIZ: Aracılık / #24)',
          description: 'Veritabanı yazımı ile mesaj kuyruğunu tek işlemde güvene alır.'
        },
        {
          key: 'circuit_breaker',
          label: 'Devre Kesici & Zarif Bozunma (TRIZ: Ön Koruma / #11)',
          description: 'Hata veren dış servisi izole ederek kaskad çökmeleri engeller.'
        },
        {
          key: 'crdt_structures',
          label: 'Çakışmasız Çoğaltılmış Veri Tipleri (CRDT) (TRIZ: Öz-Hizmet / #25)',
          description: 'Ağ kopmalarında bağımsız düğümlerin birleşirken kilitlenmeden uzlaşmasını sağlar.'
        }
      ],
      'cognitive_load' => [
        {
          key: 'modular_boundaries',
          label: 'Sıkı Sınırlar & Domain Modülleri (TRIZ: Bölümleme / #1)',
          description: 'Bağlamları (Bounded Contexts) belirleyerek ekiplerin sadece kendi etki alanını bilmesini sağlar.'
        },
        {
          key: 'convention_over_config',
          label: 'Yapılandırma Yerine Sözleşme (Convention over Config) (TRIZ: Ön Eylem / #10)',
          description: 'Tekrarlayan mimari kararları standart çerçeve kurallarına bağlar.'
        },
        {
          key: 'anti_corruption_layer',
          label: 'Bozunma Önleme Katmanı (ACL) (TRIZ: Aracılık / #24)',
          description: 'Eski veya karmaşık dış sistemleri temiz bir arayüz arkasına gizler.'
        },
        {
          key: 'code_pruning',
          label: 'Ölü Kod Temizliği & Minimalizm (TRIZ: Çıkarma / #2)',
          description: 'Kullanılmayan özellikleri ve gereksiz soyutlamaları acımasızca siler.'
        },
        {
          key: 'living_documentation',
          label: 'Yaşayan Dokümantasyon & Tip Tanımları (TRIZ: Geri Bildirim / #23)',
          description: 'Kod içi sözleşmeler ve otomatik üretilen şemalarla zihinsel sürtünmeyi düşürür.'
        }
      ]
    }.freeze

    def problems_with_fail_closed
      PROBLEMS + [FAIL_CLOSED_OPTION]
    end

    def contradictions_for(problem_key)
      candidates = CONTRADICTIONS.fetch(problem_key.to_s, default_fallback_contradictions)
      candidates + [FAIL_CLOSED_OPTION]
    end

    def solutions_for(problem_key, contradiction_key = nil)
      candidates = SOLUTIONS.fetch(problem_key.to_s, default_fallback_solutions)
      candidates + [FAIL_CLOSED_OPTION]
    end

    def find_problem(key)
      problems_with_fail_closed.find { |p| p[:key] == key.to_s }
    end

    def find_contradiction(problem_key, key)
      contradictions_for(problem_key).find { |c| c[:key] == key.to_s }
    end

    def find_solution(problem_key, key)
      solutions_for(problem_key).find { |s| s[:key] == key.to_s }
    end

    private

    def default_fallback_contradictions
      [
        { key: 'performance_cost', label: 'Genel Performans ve Yanıt Süresi Olumsuz Etkilenir' },
        { key: 'complexity_rise', label: 'Mimari ve Kod Karmaşıklığı Artar' },
        { key: 'maintenance_burden', label: 'Bakım ve Hata Ayıklama Zorlaşır' },
        { key: 'resource_cost', label: 'Altyapı ve Sunucu Maliyetleri Katlanır' },
        { key: 'scalability_limit', label: 'Gelecekteki Yatay Ölçeklenebilirlik Kısıtlanır' }
      ]
    end

    def default_fallback_solutions
      [
        { key: 'caching', label: 'Önbellekleme & Veri Saklama (TRIZ: Ön Eylem / #10)', description: 'Tekrarlayan işleri saklar.' },
        { key: 'async_queues', label: 'Asenkron Kuyruklar (TRIZ: Aracılık / #24)', description: 'İşi kuyruğa alır.' },
        { key: 'parallelization', label: 'Paralelleştirme (TRIZ: Bölümleme / #1)', description: 'İşleri paralel yürütür.' },
        { key: 'tiered_verification', label: 'Kademeli Doğrulama (TRIZ: Dinamiklik / #15)', description: 'Aşamalı kontrol uygular.' },
        { key: 'modular_boundaries', label: 'Modüler İzolasyon (TRIZ: Ayırma / #2)', description: 'Bileşenleri ayırır.' }
      ]
    end
  end
end
