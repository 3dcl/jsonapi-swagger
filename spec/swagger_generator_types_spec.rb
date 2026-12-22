# frozen_string_literal: true

require 'rails'
require 'rails/generators'
require 'active_support/core_ext/hash/indifferent_access'
require 'jsonapi/swagger'
require 'generators/jsonapi/swagger/swagger_generator'

RSpec.describe Jsonapi::SwaggerGenerator do
  column_class = Struct.new(:name, :type, :array, :null, :comment, keyword_init: true)

  def described_attribute(name)
    generator.send(:columns_with_comment)[name]
  end

  let(:generator) { described_class.new(['Machine'], {}, {}) }
  let(:type_info) { {} }
  let(:columns) { [] }

  before do
    resource = double('resource', attribute_type_info: type_info.with_indifferent_access)
    model = double('model', columns: columns)
    allow(generator).to receive_messages(resource_klass: resource, model_klass: model)
  end

  describe 'date and time columns' do
    {
      date: 'date', datetime: 'date-time', timestamp: 'date-time', timestamptz: 'date-time', time: nil
    }.each do |column_type, format|
      context "with a #{column_type} column" do
        let(:columns) { [column_class.new(name: 'at', type: column_type, array: false, null: true)] }

        it 'is a string' do
          expect(described_attribute(:at)).to include(type: 'string')
          expect(described_attribute(:at)[:format]).to eq(format)
        end

        context 'when the resource declares the column type' do
          let(:type_info) { { at: { type: column_type } } }

          it 'is still a string' do
            expect(described_attribute(:at)).to include(type: 'string')
            expect(described_attribute(:at)[:format]).to eq(format)
          end
        end
      end
    end
  end

  describe 'computed date and time attributes' do
    let(:type_info) do
      { hash_form: { type: :datetime }, symbol_form: :date, declared: { type: :string, format: :'date-time' },
        nullable: { type: %w[string null], format: 'date-time' } }
    end

    it 'maps a declared date or time type to a string with its format' do
      expect(described_attribute(:hash_form)).to include(type: 'string', format: 'date-time')
      expect(described_attribute(:symbol_form)).to include(type: 'string', format: 'date')
    end

    it 'keeps a declared format' do
      expect(described_attribute(:declared)).to include(type: :string, format: :'date-time')
      expect(described_attribute(:nullable)).to include(type: %w[string null], format: 'date-time')
    end
  end

  describe 'array item types' do
    let(:type_info) do
      { ids: { type: :array, items_type: :integer }, names: { type: :array, items_type: :string },
        contact_ids: { type: :array, items: { type: :integer } }, unknown: { type: :array },
        scores: { type: :array, items: { type: %w[integer null] } } }
    end
    let(:columns) do
      [column_class.new(name: 'tags', type: :text, array: true, null: true),
       column_class.new(name: 'dates', type: :datetime, array: true, null: true),
       column_class.new(name: 'counts', type: :bigint, array: true, null: true)]
    end

    it 'reads items_type and items' do
      expect { @items = %i[ids names contact_ids].map { |a| described_attribute(a)[:items_type] } }
        .not_to output.to_stderr
      expect(@items).to eq(%i[integer string integer])
    end

    it 'maps the type of an array column to an OpenAPI type' do
      expect { @items = %i[tags dates counts].map { |a| described_attribute(a)[:items_type] } }
        .not_to output.to_stderr
      expect(@items).to eq(%i[string string integer])
    end

    it 'keeps a list of item types' do
      expect(described_attribute(:scores)).to include(items_type: %w[integer null])
    end

    it 'names the attribute when it has to guess' do
      expect { described_attribute(:unknown) }
        .to output(/MachineResource.*unknown.*items_type/).to_stderr
      expect(described_attribute(:unknown)).to include(items_type: :string)
    end
  end

  describe 'types in the generated request spec' do
    it 'writes a single type as a symbol' do
      expect(generator.send(:ruby_type, 'integer')).to eq(':integer')
    end

    it 'writes a list of types as an array, not as a symbol' do
      expect(generator.send(:ruby_type, [:integer, 'null'])).to eq('[:integer, :null]')
    end

    it 'leaves no type in the template interpolated as a symbol' do
      template = File.read(File.join(described_class.source_root, 'swagger.rb.erb'))

      expect(template).not_to match(/type: :<%=/)
    end
  end
end
